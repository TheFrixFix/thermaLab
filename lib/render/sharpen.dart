import 'dart:typed_data';

/// How strongly the picture's edges are sharpened, chosen by the user.
/// [amount] is how many times the picture's difference from a blurred copy
/// is added to it. [medium] came closest to the camera's own detail
/// enhancement in the display research.
enum Sharpening {
  off(0, 'Off'),
  light(0.75, 'Light'),
  medium(1.5, 'Medium'),
  strong(2.5, 'Strong');

  const Sharpening(this.amount, this.label);

  final double amount;
  final String label;
}

/// Unsharp mask of strength [amount] on a picture's brightness levels
/// (0..255, one per pixel, row by row, NaN for pixels without a value).
/// Brightens the light side and darkens the dark side of every edge about
/// two pixels wide, the crisp outline of the camera's own picture. Returns a new list clamped
/// to 0..255; NaN pixels stay NaN.
///
/// Only the picture is sharpened, never temperatures: the halos it adds
/// are not temperature differences. The browser viewer has a copy in
/// `assets/web/index.html`; change both together.
Float32List sharpenLevels(
  Float32List levels,
  int width,
  int height,
  double amount,
) {
  final Float32List base = _blur3(_blur3(levels, width, height), width, height);
  final Float32List out = Float32List(levels.length);
  for (int i = 0; i < levels.length; i++) {
    final double v = levels[i];
    final double b = base[i];
    if (v.isNaN) {
      out[i] = double.nan;
    } else if (b.isNaN) {
      out[i] = v;
    } else {
      final double s = v + amount * (v - b);
      out[i] = s < 0 ? 0 : (s > 255 ? 255 : s);
    }
  }
  return out;
}

/// 3×3 mean, the border repeated outward. NaN pixels are left out of the
/// mean; a pixel with no value in its window becomes NaN.
Float32List _blur3(Float32List a, int w, int h) {
  final Float32List rowSum = Float32List(w * h);
  final Float32List rowCount = Float32List(w * h);
  for (int y = 0; y < h; y++) {
    final int row = y * w;
    for (int x = 0; x < w; x++) {
      double sum = 0;
      double count = 0;
      for (int dx = -1; dx <= 1; dx++) {
        final int xx = (x + dx).clamp(0, w - 1);
        final double v = a[row + xx];
        if (!v.isNaN) {
          sum += v;
          count++;
        }
      }
      rowSum[row + x] = sum;
      rowCount[row + x] = count;
    }
  }
  final Float32List out = Float32List(w * h);
  for (int y = 0; y < h; y++) {
    for (int x = 0; x < w; x++) {
      double sum = 0;
      double count = 0;
      for (int dy = -1; dy <= 1; dy++) {
        final int i = (y + dy).clamp(0, h - 1) * w + x;
        sum += rowSum[i];
        count += rowCount[i];
      }
      out[y * w + x] = count > 0 ? sum / count : double.nan;
    }
  }
  return out;
}
