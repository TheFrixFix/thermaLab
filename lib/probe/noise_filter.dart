import 'dart:math' as math;
import 'dart:typed_data';

/// Light noise filter for the picture only: a 3x3 sigma filter with a
/// speckle rule, on temperatures in °C. Measured temperatures, markers,
/// the scale and readouts never see it.
///
/// Each pixel becomes the mean of itself and those of its 8 neighbours
/// within [threshold] of it: a plain surface is averaged, while across an
/// edge or a small hot spot the other side is left out, so edges and peaks
/// keep their values. A pixel with fewer than 3 similar pixels (itself
/// included) is a speckle candidate and takes the median of its
/// neighbours, but only within [speckleCap] of it, so a steep peak is not
/// cut off. The output is never beyond its pixel's neighbourhood, so the
/// picture stays inside the scale, and it keeps full float precision, so
/// gentle gradients show no flat patches.
///
/// The threshold follows the camera's noise: a robust per-frame estimate
/// whose floor is tracked over time (fast down, slow up), so texture and
/// motion do not raise it. Chosen on a P2 Pro, where it comes out at about
/// 0.15 °C; the recordings and analysis are on the research/display-agc
/// branch.
class NoiseFilter {
  /// Threshold as a multiple of [estimateNoise]'s value.
  static const double thresholdPerNoise = 7;

  /// Speckle limit as a multiple of the threshold (0.4 °C at 0.15 °C).
  static const double capPerThreshold = 8 / 3;

  /// Limits of the threshold in °C, for very quiet or very busy cameras.
  static const double minThreshold = 0.05;
  static const double maxThreshold = 0.3;

  /// Time constants in seconds of the noise floor: falling and rising.
  static const double fallTime = 1;
  static const double riseTime = 20;

  double? _noise;
  Float32List _out = Float32List(0);

  /// Current threshold in °C, or null before the first frame.
  double? get threshold => _noise == null
      ? null
      : (_noise! * thresholdPerNoise).clamp(minThreshold, maxThreshold);

  /// Speckle limit in °C belonging to [threshold].
  double get speckleCap => (threshold ?? minThreshold) * capPerThreshold;

  /// Forgets the noise estimate (other camera).
  void reset() => _noise = null;

  /// Filters [temps] (°C per pixel, NaN where unknown), [dt] seconds after
  /// the previous frame. The result is reused by the next call.
  Float32List apply(Float32List temps, int width, int height, double dt) {
    final double? estimate = estimateNoise(temps, width, height);
    if (estimate != null) {
      final double? n = _noise;
      if (n == null) {
        _noise = estimate;
      } else {
        final double tau = estimate < n ? fallTime : riseTime;
        _noise = n + (estimate - n) * (1 - math.exp(-dt / tau));
      }
    }
    if (_out.length != temps.length) _out = Float32List(temps.length);
    final double? thr = threshold;
    if (thr == null) {
      _out.setAll(0, temps);
    } else {
      sigmaFilter(temps, _out, width, height, thr, speckleCap);
    }
    return _out;
  }
}

/// Pixel noise of one frame in °C: the mean of the smaller half of
/// |pixel − mean of its 4 neighbours| over every second row and column.
/// Edges and texture fill the upper half, so on most scenes this measures
/// the grain; unlike the plain median it is not stuck to the camera's
/// temperature steps. Null when too few pixels are known.
double? estimateNoise(Float32List t, int w, int h) {
  const double bin = 0.0025;
  const int bins = 400;
  final Uint32List count = Uint32List(bins + 1);
  final Float64List sum = Float64List(bins + 1);
  int n = 0;
  for (int y = 1; y < h - 1; y += 2) {
    for (int x = 1; x < w - 1; x += 2) {
      final int i = y * w + x;
      final double d = (t[i] - (t[i - w] + t[i + w] + t[i - 1] + t[i + 1]) / 4)
          .abs();
      if (d.isNaN) continue;
      final int k = math.min(bins, (d / bin).floor());
      count[k]++;
      sum[k] += d;
      n++;
    }
  }
  if (n < 16) return null;
  final int half = n ~/ 2;
  int taken = 0;
  double total = 0;
  for (int k = 0; k <= bins && taken < half; k++) {
    final int c = count[k];
    if (c == 0) continue;
    final int use = math.min(c, half - taken);
    total += sum[k] * use / c;
    taken += use;
  }
  return total / taken;
}

/// The sigma filter with the speckle rule from [src] into [dst], both
/// width × height temperatures; see [NoiseFilter]. Edge pixels repeat the
/// outermost row and column. NaN pixels stay NaN and count as dissimilar.
void sigmaFilter(
  Float32List src,
  Float32List dst,
  int w,
  int h,
  double thr,
  double cap,
) {
  final Float64List nb = Float64List(8);
  for (int y = 0; y < h; y++) {
    final int up = (y > 0 ? y - 1 : 0) * w;
    final int row = y * w;
    final int down = (y < h - 1 ? y + 1 : h - 1) * w;
    for (int x = 0; x < w; x++) {
      final int l = x > 0 ? x - 1 : 0;
      final int r = x < w - 1 ? x + 1 : w - 1;
      final double c = src[row + x];
      nb[0] = src[up + l];
      nb[1] = src[up + x];
      nb[2] = src[up + r];
      nb[3] = src[row + l];
      nb[4] = src[row + r];
      nb[5] = src[down + l];
      nb[6] = src[down + x];
      nb[7] = src[down + r];
      double sum = c;
      int similar = 1;
      for (int k = 0; k < 8; k++) {
        final double d = nb[k] - c;
        if (d <= thr && d >= -thr) {
          sum += nb[k];
          similar++;
        }
      }
      if (similar >= 3 || c.isNaN) {
        dst[row + x] = sum / similar;
        continue;
      }
      // Speckle candidate: median of the 8 neighbours, if all are known.
      bool known = true;
      for (int k = 0; k < 8; k++) {
        if (nb[k].isNaN) known = false;
      }
      if (!known) {
        dst[row + x] = c;
        continue;
      }
      for (int i = 1; i < 8; i++) {
        final double v = nb[i];
        int j = i - 1;
        while (j >= 0 && nb[j] > v) {
          nb[j + 1] = nb[j];
          j--;
        }
        nb[j + 1] = v;
      }
      final double median = (nb[3] + nb[4]) / 2;
      dst[row + x] = (c - median).abs() < cap ? median : c;
    }
  }
}
