import 'dart:math' as math;
import 'dart:typed_data';

/// How strongly the picture's grain is smoothed, chosen by the user:
/// [passes] is how often the filter runs. On a plain surface one pass
/// leaves about 43 % of the grain and two about 25 %, while an edge of
/// 0.5 °C keeps its height in both. A second pass rather than a higher
/// threshold, since 3x3 pixels are the most one pass can average; a lower
/// threshold looked no different from off on a P2 Pro. Normal by default:
/// in testing it was clearly less noisy than light without looking
/// smoothed.
enum NoiseFiltering {
  off(0, 'Off'),
  light(1, 'Light'),
  normal(2, 'Normal');

  const NoiseFiltering(this.passes, this.label);

  final int passes;
  final String label;
}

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
/// branch. The user's [NoiseFiltering] level sets how often the filter
/// runs.
///
/// The web viewer runs a copy of [sigmaFilter] with the [threshold],
/// [speckleCap] and number of passes the phone sends, so the constants
/// live only here.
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
  Float32List _pass = Float32List(0);
  final Uint32List _count = Uint32List(_bins + 1);
  final Float64List _sum = Float64List(_bins + 1);

  /// Current threshold in °C, or null before the first frame.
  double? get threshold => _noise == null
      ? null
      : (_noise! * thresholdPerNoise).clamp(minThreshold, maxThreshold);

  /// Speckle limit in °C belonging to [threshold].
  double get speckleCap => (threshold ?? minThreshold) * capPerThreshold;

  /// Forgets the noise estimate (other camera, or the filter was off and
  /// the camera may have changed meanwhile).
  void reset() => _noise = null;

  /// Filters [temps] (°C per pixel, NaN where unknown) at [level], [dt]
  /// seconds after the previous call. The noise estimate does not depend
  /// on the level. The result is overwritten by the next call.
  Float32List apply(
    Float32List temps,
    int width,
    int height,
    double dt, {
    NoiseFiltering level = NoiseFiltering.normal,
  }) {
    final double? estimate = estimateNoise(
      temps,
      width,
      height,
      count: _count,
      sum: _sum,
    );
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
    if (thr == null || level.passes == 0) {
      _out.setAll(0, temps);
      return _out;
    }
    // Every pass but the last into a scratch buffer, so the last one
    // lands in the result.
    Float32List src = temps;
    for (int p = 1; p < level.passes; p++) {
      if (_pass.length != temps.length) _pass = Float32List(temps.length);
      final Float32List dst = identical(src, _pass) ? _out : _pass;
      sigmaFilter(src, dst, width, height, thr, speckleCap);
      src = dst;
    }
    if (identical(src, _out)) {
      _pass.setAll(0, _out);
      src = _pass;
    }
    sigmaFilter(src, _out, width, height, thr, speckleCap);
    return _out;
  }
}

const double _bin = 0.0025;
const int _bins = 400;

/// Pixel noise of one frame in °C: the mean of the smaller half of
/// |pixel − mean of its 4 neighbours| over every second row and column.
/// Edges and texture fill the upper half, so on most scenes this measures
/// the grain; unlike the plain median it is not stuck to the camera's
/// temperature steps. Null when too few pixels are known. [count] and
/// [sum] are scratch histograms of 401 bins, reused between frames.
double? estimateNoise(
  Float32List t,
  int w,
  int h, {
  Uint32List? count,
  Float64List? sum,
}) {
  count = count?..fillRange(0, _bins + 1, 0);
  sum = sum?..fillRange(0, _bins + 1, 0);
  count ??= Uint32List(_bins + 1);
  sum ??= Float64List(_bins + 1);
  int n = 0;
  for (int y = 1; y < h - 1; y += 2) {
    for (int x = 1; x < w - 1; x += 2) {
      final int i = y * w + x;
      final double d = (t[i] - (t[i - w] + t[i + w] + t[i - 1] + t[i + 1]) / 4)
          .abs();
      if (d.isNaN) continue;
      final int k = math.min(_bins, (d / _bin).floor());
      count[k]++;
      sum[k] += d;
      n++;
    }
  }
  if (n < 16) return null;
  final int half = n ~/ 2;
  int taken = 0;
  double total = 0;
  for (int k = 0; k <= _bins && taken < half; k++) {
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
///
/// Inner pixels take a fast path without clamping that handles all but
/// speckle candidates; the border and the candidates go through
/// [_pixel].
void sigmaFilter(
  Float32List src,
  Float32List dst,
  int w,
  int h,
  double thr,
  double cap,
) {
  final Float64List nb = Float64List(8);
  void border(int x, int y) {
    final int up = (y > 0 ? y - 1 : 0) * w;
    final int row = y * w;
    final int down = (y < h - 1 ? y + 1 : h - 1) * w;
    final int l = x > 0 ? x - 1 : 0;
    final int r = x < w - 1 ? x + 1 : w - 1;
    nb[0] = src[up + l];
    nb[1] = src[up + x];
    nb[2] = src[up + r];
    nb[3] = src[row + l];
    nb[4] = src[row + r];
    nb[5] = src[down + l];
    nb[6] = src[down + x];
    nb[7] = src[down + r];
    dst[row + x] = _pixel(src[row + x], nb, thr, cap);
  }

  for (int x = 0; x < w; x++) {
    border(x, 0);
    if (h > 1) border(x, h - 1);
  }
  for (int y = 1; y < h - 1; y++) {
    border(0, y);
    if (w > 1) border(w - 1, y);
    final int end = y * w + w - 1;
    for (int i = y * w + 1; i < end; i++) {
      final double c = src[i];
      final double lo = c - thr;
      final double hi = c + thr;
      double sum = c;
      int n = 1;
      double v = src[i - w - 1];
      if (v >= lo && v <= hi) {
        sum += v;
        n++;
      }
      v = src[i - w];
      if (v >= lo && v <= hi) {
        sum += v;
        n++;
      }
      v = src[i - w + 1];
      if (v >= lo && v <= hi) {
        sum += v;
        n++;
      }
      v = src[i - 1];
      if (v >= lo && v <= hi) {
        sum += v;
        n++;
      }
      v = src[i + 1];
      if (v >= lo && v <= hi) {
        sum += v;
        n++;
      }
      v = src[i + w - 1];
      if (v >= lo && v <= hi) {
        sum += v;
        n++;
      }
      v = src[i + w];
      if (v >= lo && v <= hi) {
        sum += v;
        n++;
      }
      v = src[i + w + 1];
      if (v >= lo && v <= hi) {
        sum += v;
        n++;
      }
      if (n >= 3 || c.isNaN) {
        dst[i] = sum / n;
        continue;
      }
      nb[0] = src[i - w - 1];
      nb[1] = src[i - w];
      nb[2] = src[i - w + 1];
      nb[3] = src[i - 1];
      nb[4] = src[i + 1];
      nb[5] = src[i + w - 1];
      nb[6] = src[i + w];
      nb[7] = src[i + w + 1];
      dst[i] = _pixel(c, nb, thr, cap);
    }
  }
}

/// One pixel [c] with its 8 neighbours [nb], which it may reorder.
double _pixel(double c, Float64List nb, double thr, double cap) {
  double sum = c;
  int similar = 1;
  bool known = true;
  for (int k = 0; k < 8; k++) {
    final double d = nb[k] - c;
    if (d <= thr && d >= -thr) {
      sum += nb[k];
      similar++;
    }
    if (nb[k].isNaN) known = false;
  }
  if (similar >= 3 || c.isNaN) return sum / similar;
  // Speckle candidate: median of the 8 neighbours, if all are known.
  if (!known) return c;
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
  return (c - median).abs() < cap ? median : c;
}
