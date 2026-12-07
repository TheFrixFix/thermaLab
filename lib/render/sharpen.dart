import 'dart:math' as math;
import 'dart:typed_data';

/// How strongly the picture's edges are sharpened, chosen by the user.
/// [amount] is how many times the picture's difference from a blurred copy
/// is added to it. [strong] came closest to the camera's own detail
/// enhancement in the display research.
enum Sharpening {
  off(0, 'Off'),
  light(0.4, 'Light'),
  medium(0.75, 'Medium'),
  strong(1.5, 'Strong');

  const Sharpening(this.amount, this.label);

  final double amount;
  final String label;
}

/// Differences from the blurred picture up to this many °C are taken for
/// sensor noise and not sharpened. A pixel's noise is about 0.065 °C, and
/// so is its difference from the blurred picture; 0.1 °C is about 1.6
/// times that, the same strictness as the display research's noise filter
/// threshold, which compares two pixels.
const double sharpenNoiseFloor = 0.1;

/// Edge sharpening of a picture's brightness levels (0..255, one per pixel,
/// row by row, NaN for pixels without a value): an unsharp mask that
/// steepens edges blurred by the optics, the crisp look of the camera's own
/// picture. The blurred copy is a 5×5 mean weighted 1, 2, 3, 2, 1 along
/// each axis (two 3×3 means in a row), the border repeated outward.
///
/// Two limits keep it close to the measured picture:
/// - Overshoot limit: no pixel is drawn lighter or darker than the
///   lightest or darkest of its 3×3 neighbours, so edges get steeper
///   without the light and dark rims of a plain unsharp mask.
/// - Noise threshold: the first `threshold` levels of every difference
///   from the blurred copy are left out (soft coring), so pixel noise is
///   not boosted while real edges still are.
///
/// Only the picture is sharpened, never temperatures. The browser viewer
/// has a copy in `assets/web/index.html`; change both together.
///
/// Built for speed, since it runs on every frame: two passes over the
/// picture. The first, along each row, takes the weighted 5-pixel sum and
/// the 3-pixel minimum and maximum from one sliding window. The second,
/// down each column, finishes the blur and the 3×3 extremes and writes the
/// result with the threshold and the limit applied. The buffers are kept
/// between frames, so a frame allocates nothing.
class Sharpener {
  Float64List _sum = Float64List(0);
  Float64List _min = Float64List(0);
  Float64List _max = Float64List(0);

  /// Sharpens [levels] in place, [width] × [height] pixels, by [amount],
  /// leaving differences up to [threshold] levels alone. NaN pixels stay
  /// NaN; their neighbours treat them as the mean of the pixels around
  /// them.
  void apply(
    Float32List levels,
    int width,
    int height,
    double amount, {
    double threshold = 0,
  }) {
    final int w = width;
    final int h = height;
    final int n = w * h;
    if (amount <= 0 || w < 2 || h < 2 || levels.length < n) return;
    if (_sum.length != n) {
      _sum = Float64List(n);
      _min = Float64List(n);
      _max = Float64List(n);
    }
    final Float64List sum = _sum;
    final Float64List mins = _min;
    final Float64List maxs = _max;
    final Float32List a = levels;
    final List<int>? missing = _fillMissing(a, w, h);

    // Along each row: window l2 l1 c r1 r2 around x.
    for (int row = 0; row < n; row += w) {
      final int last = row + w - 1;
      double l2 = a[row];
      double l1 = l2;
      double c = l2;
      double r1 = a[row + 1];
      double r2 = w > 2 ? a[row + 2] : r1;
      for (int i = row; i <= last; i++) {
        sum[i] = l2 + r2 + 2 * (l1 + r1) + 3 * c;
        double lo = l1 < c ? l1 : c;
        double hi = l1 > c ? l1 : c;
        if (r1 < lo) lo = r1;
        if (r1 > hi) hi = r1;
        mins[i] = lo;
        maxs[i] = hi;
        l2 = l1;
        l1 = c;
        c = r1;
        r1 = r2;
        r2 = i + 3 <= last ? a[i + 3] : a[last];
      }
    }

    // Down each column, rows u2 u1 y d1 d2, and the result.
    const double scale = 1 / 81;
    for (int y = 0; y < h; y++) {
      final int u2 = (y > 1 ? y - 2 : 0) * w;
      final int u1 = (y > 0 ? y - 1 : 0) * w;
      final int at = y * w;
      final int d1 = (y + 1 < h ? y + 1 : h - 1) * w;
      final int d2 = (y + 2 < h ? y + 2 : h - 1) * w;
      for (int x = 0; x < w; x++) {
        final int i = at + x;
        final double v = a[i];
        final double base =
            (sum[u2 + x] +
                sum[d2 + x] +
                2 * (sum[u1 + x] + sum[d1 + x]) +
                3 * sum[i]) *
            scale;
        final double d = v - base;
        final double excess = (d < 0 ? -d : d) - threshold;
        if (excess <= 0) continue;
        final double s = v + amount * (d < 0 ? -excess : excess);
        double lo = mins[u1 + x];
        double hi = maxs[u1 + x];
        final double lo1 = mins[i];
        final double lo2 = mins[d1 + x];
        final double hi1 = maxs[i];
        final double hi2 = maxs[d1 + x];
        if (lo1 < lo) lo = lo1;
        if (lo2 < lo) lo = lo2;
        if (hi1 > hi) hi = hi1;
        if (hi2 > hi) hi = hi2;
        a[i] = s < lo ? lo : (s > hi ? hi : s);
      }
    }
    if (missing != null) {
      for (final int i in missing) {
        a[i] = double.nan;
      }
    }
  }

  /// Gives each NaN pixel a stand-in value so the passes need no checks,
  /// working inward from the edge of each patch: every round, the NaN
  /// pixels next to a filled one get the mean of their filled neighbours.
  /// So a valid pixel's blur only ever sees values of the picture around
  /// it, never an arbitrary fill, and a patch adds no rim. Returns the NaN
  /// pixels, or null if there are none, the usual case.
  static List<int>? _fillMissing(Float32List a, int w, int h) {
    List<int>? missing;
    for (int i = 0; i < w * h; i++) {
      if (a[i].isNaN) (missing ??= <int>[]).add(i);
    }
    if (missing == null) return null;
    List<int> pending = missing;
    final List<int> done = <int>[];
    final List<double> values = <double>[];
    while (pending.isNotEmpty) {
      final List<int> rest = <int>[];
      done.clear();
      values.clear();
      for (final int i in pending) {
        final int x = i % w;
        final int y = i ~/ w;
        double sum = 0;
        int count = 0;
        for (int yy = math.max(y - 1, 0); yy <= math.min(y + 1, h - 1); yy++) {
          for (
            int xx = math.max(x - 1, 0);
            xx <= math.min(x + 1, w - 1);
            xx++
          ) {
            final double v = a[yy * w + xx];
            if (!v.isNaN) {
              sum += v;
              count++;
            }
          }
        }
        if (count > 0) {
          done.add(i);
          values.add(sum / count);
        } else {
          rest.add(i);
        }
      }
      if (done.isEmpty) {
        // No valid pixel anywhere: nothing to sharpen against.
        for (final int i in rest) {
          a[i] = 0;
        }
        break;
      }
      // Written after the round, so the result does not depend on order.
      for (int k = 0; k < done.length; k++) {
        a[done[k]] = values[k];
      }
      pending = rest;
    }
    return missing;
  }
}
