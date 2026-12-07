import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:t2s_thermal/render/sharpen.dart';

void main() {
  const int w = 12;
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

  test('a flat picture stays unchanged', () {
    final Float32List a = picture((int x, int y) => 100);
    expect(sharpenLevels(a, w, h, 1.5), everyElement(closeTo(100, 1e-3)));
  });

  test('an edge gets a light and a dark outline, far pixels stay', () {
    // Dark left half, light right half.
    final Float32List a = picture((int x, int y) => x < 6 ? 80 : 160);
    final Float32List s = sharpenLevels(a, w, h, 1.5);
    final int row = 4 * w;
    expect(s[row + 5], lessThan(80)); // dark side darker
    expect(s[row + 6], greaterThan(160)); // light side lighter
    expect(s[row + 0], closeTo(80, 1e-3));
    expect(s[row + 11], closeTo(160, 1e-3));
  });

  test('results stay within 0..255', () {
    final Float32List a = picture((int x, int y) => x < 6 ? 0 : 255);
    final Float32List s = sharpenLevels(a, w, h, 1.5);
    expect(s, everyElement(inInclusiveRange(0, 255)));
    expect(s[4 * w + 5], 0);
    expect(s[4 * w + 6], 255);
  });

  test('pixels without a value stay empty and do not spread', () {
    final Float32List a = picture((int x, int y) => 100);
    a[3 * w + 4] = double.nan;
    final Float32List s = sharpenLevels(a, w, h, 1.5);
    expect(s[3 * w + 4].isNaN, isTrue);
    expect(s[3 * w + 5], closeTo(100, 1e-3));
  });

  test('a stronger level gives a stronger outline', () {
    final Float32List a = picture((int x, int y) => x < 6 ? 80 : 160);
    double light(Sharpening s) => sharpenLevels(a, w, h, s.amount)[4 * w + 6];
    expect(light(Sharpening.off), closeTo(160, 1e-3));
    expect(light(Sharpening.light), greaterThan(160));
    expect(light(Sharpening.medium), greaterThan(light(Sharpening.light)));
    expect(light(Sharpening.strong), greaterThan(light(Sharpening.medium)));
  });

  test('the input is not changed', () {
    final Float32List a = picture((int x, int y) => x < 6 ? 80 : 160);
    final Float32List copy = Float32List.fromList(a);
    sharpenLevels(a, w, h, 1.5);
    expect(a, copy);
  });
}
