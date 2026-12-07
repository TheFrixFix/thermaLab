import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:t2s_thermal/render/sharpen.dart';

void main() {
  const int w = 16;
  const int h = 8;

  Float32List picture(double Function(int x, int y) f) {
    final Float32List a = Float32List(w * h);
    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        a[y * w + x] = f(x, y);
      }
    }
    return a;
  }

  // An edge blurred by the optics: 80 on the left, 160 on the right, a
  // ramp of 20 per pixel between x = 6 and x = 10.
  double ramp(int x, int y) => (80 + 20 * (x - 6)).clamp(80, 160).toDouble();

  Float32List sharpened(Float32List a, double amount, {double threshold = 0}) {
    final Float32List out = Float32List.fromList(a);
    Sharpener().apply(out, w, h, amount, threshold: threshold);
    return out;
  }

  /// Reference: the plain unsharp mask with the 5×5 kernel, one pixel at
  /// a time, then the
  /// threshold and overshoot limit, with the border repeated outward.
  Float32List reference(Float32List a, double amount, double threshold) {
    double at(Float32List p, int x, int y) =>
        p[y.clamp(0, h - 1) * w + x.clamp(0, w - 1)];
    const List<double> k = <double>[1, 2, 3, 2, 1];
    final Float32List base = picture((int x, int y) {
      double s = 0;
      for (int dy = -2; dy <= 2; dy++) {
        for (int dx = -2; dx <= 2; dx++) {
          s += k[dy + 2] * k[dx + 2] * at(a, x + dx, y + dy);
        }
      }
      return s / 81;
    });
    return picture((int x, int y) {
      final double v = at(a, x, y);
      final double d = v - base[y * w + x];
      final double e = d.abs() - threshold;
      if (e <= 0) return v;
      double lo = double.infinity;
      double hi = double.negativeInfinity;
      for (int dy = -1; dy <= 1; dy++) {
        for (int dx = -1; dx <= 1; dx++) {
          lo = math.min(lo, at(a, x + dx, y + dy));
          hi = math.max(hi, at(a, x + dx, y + dy));
        }
      }
      return (v + amount * d.sign * e).clamp(lo, hi);
    });
  }

  test('a flat picture stays unchanged', () {
    final Float32List a = picture((int x, int y) => 100);
    expect(sharpened(a, 1.5), everyElement(closeTo(100, 1e-3)));
  });

  test('a blurred edge gets steeper, far pixels stay', () {
    final Float32List a = picture(ramp);
    final Float32List s = sharpened(a, 1.5);
    final int row = 4 * w;
    expect(s[row + 7], lessThan(a[row + 7])); // dark end of the ramp darker
    expect(s[row + 9], greaterThan(a[row + 9])); // light end lighter
    expect(s[row + 0], closeTo(80, 1e-3));
    expect(s[row + 15], closeTo(160, 1e-3));
  });

  test('no rims: nothing beyond its neighbours, unlike a plain mask', () {
    final Float32List a = picture(ramp);
    final Float32List s = sharpened(a, 1.5);
    expect(s, everyElement(inInclusiveRange(80, 160)));
    // Pixel 10 is 160 with a lower neighbour, so a plain mask lifts it.
    expect(s[4 * w + 10], 160);
    // A perfect step is already as steep as it gets.
    final Float32List step = picture((int x, int y) => x < 8 ? 0 : 255);
    expect(sharpened(step, 2.5), step);
  });

  test('differences up to the threshold are left alone', () {
    // Noise-like checkerboard of ±2 levels.
    final Float32List a = picture((int x, int y) => (x + y).isEven ? 102 : 98);
    expect(sharpened(a, 1.5, threshold: 3), a);
    // A real edge is still sharpened.
    final Float32List edge = picture(ramp);
    expect(sharpened(edge, 1.5, threshold: 1), isNot(edge));
  });

  test('matches the straightforward reference', () {
    final math.Random r = math.Random(1);
    final Float32List a = picture(
      (int x, int y) => ramp(x, y) + r.nextDouble() * 10,
    );
    for (final (double amount, double threshold) in <(double, double)>[
      (0.4, 0),
      (1.5, 0),
      (1.5, 4),
      (2.5, 8),
    ]) {
      final Float32List s = sharpened(a, amount, threshold: threshold);
      final Float32List ref = reference(a, amount, threshold);
      for (int i = 0; i < w * h; i++) {
        expect(s[i], closeTo(ref[i], 1e-3), reason: 'pixel $i');
      }
    }
  });

  test('pixels without a value stay empty and do not spread', () {
    final Float32List a = picture((int x, int y) => 100);
    a[3 * w + 4] = double.nan;
    final Float32List s = sharpened(a, 1.5);
    expect(s[3 * w + 4].isNaN, isTrue);
    expect(s[3 * w + 5], closeTo(100, 1e-3));
  });

  test('a large patch without values adds no rim around it', () {
    // Brightness rising downwards, the left third empty (model without a
    // temperature there). Beside the patch each pixel has a lighter
    // neighbour below, so a fill that pulled its blur down would lift it.
    final Float32List a = picture(
      (int x, int y) => x < 5 ? double.nan : 100 + 10.0 * y,
    );
    final Float32List s = sharpened(a, 1.5);
    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        if (x < 5) {
          expect(s[y * w + x].isNaN, isTrue);
        } else if (y >= 2 && y < h - 2) {
          // Away from the top and bottom border, where the repeated
          // border bends the ramp. The fill is an estimate, so allow a
          // fraction of a level; a fill of 0 lifted these by 10.
          expect(s[y * w + x], closeTo(a[y * w + x], 1), reason: '($x, $y)');
        }
      }
    }
  });

  test('a picture without any value stays empty', () {
    final Float32List a = picture((int x, int y) => double.nan);
    expect(sharpened(a, 1.5).every((double v) => v.isNaN), isTrue);
  });

  test('a stronger level moves an edge pixel further', () {
    final Float32List a = picture(ramp);
    double light(Sharpening s) => sharpened(a, s.amount)[4 * w + 9];
    expect(light(Sharpening.off), closeTo(140, 1e-3));
    expect(light(Sharpening.light), greaterThan(140));
    expect(light(Sharpening.medium), greaterThan(light(Sharpening.light)));
    expect(light(Sharpening.strong), greaterThan(light(Sharpening.medium)));
  });

  test('one sharpener handles pictures of different sizes', () {
    final Sharpener s = Sharpener();
    final Float32List small = Float32List.fromList(List<double>.filled(9, 50));
    s.apply(small, 3, 3, 1.5);
    expect(small, everyElement(closeTo(50, 1e-3)));
    final Float32List big = picture(ramp);
    s.apply(big, w, h, 1.5);
    expect(big[4 * w + 9], greaterThan(140));
  });
}
