// Pins the picture's noise filter: grain falls, edges, small hot spots
// and unknown pixels keep their values, and the threshold follows the
// camera's noise floor.

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:t2s_thermal/probe/noise_filter.dart';

const int w = 64;
const int h = 48;

/// Gaussian noise of [sigma] °C around [base] (x, y).
Float32List noisy(
  double sigma, {
  int seed = 1,
  double Function(int, int)? base,
}) {
  final math.Random r = math.Random(seed);
  final Float32List t = Float32List(w * h);
  for (int y = 0; y < h; y++) {
    for (int x = 0; x < w; x++) {
      final double g =
          math.sqrt(-2 * math.log(1 - r.nextDouble())) *
          math.cos(2 * math.pi * r.nextDouble());
      t[y * w + x] = (base?.call(x, y) ?? 20) + sigma * g;
    }
  }
  return t;
}

double spread(Float32List t) {
  final double mean = t.reduce((double a, double b) => a + b) / t.length;
  double s = 0;
  for (final double v in t) {
    s += (v - mean) * (v - mean);
  }
  return math.sqrt(s / t.length);
}

Float32List filter(Float32List src, {double thr = 0.15, double cap = 0.4}) {
  final Float32List out = Float32List(src.length);
  sigmaFilter(src, out, w, h, thr, cap);
  return out;
}

void main() {
  group('sigma filter', () {
    test('roughly halves the grain of a plain surface', () {
      final Float32List t = noisy(0.065);
      final double ratio = spread(filter(t)) / spread(t);
      expect(ratio, inInclusiveRange(0.35, 0.6));
    });

    test('keeps a sharp edge', () {
      final Float32List t = noisy(
        0.03,
        base: (int x, int y) => x < 32 ? 20 : 25,
      );
      final Float32List out = filter(t);
      for (int y = 0; y < h; y++) {
        expect(out[y * w + 31], lessThan(20.2));
        expect(out[y * w + 32], greaterThan(24.8));
      }
    });

    test('keeps a steep single hot pixel, removes a small speckle', () {
      final Float32List t = Float32List(w * h)..fillRange(0, w * h, 20);
      t[10 * w + 10] = 25; // a flame's peak: far beyond the speckle cap
      t[30 * w + 30] = 20.3; // a speckle: beyond the threshold, within the cap
      final Float32List out = filter(t);
      expect(out[10 * w + 10], 25);
      expect(out[10 * w + 11], 20);
      expect(out[30 * w + 30], 20);
    });

    test('never leaves the range of the neighbourhood', () {
      final Float32List t = noisy(0.2, seed: 3);
      final Float32List out = filter(t);
      for (int y = 1; y < h - 1; y++) {
        for (int x = 1; x < w - 1; x++) {
          double lo = double.infinity;
          double hi = -double.infinity;
          for (int dy = -1; dy <= 1; dy++) {
            for (int dx = -1; dx <= 1; dx++) {
              final double v = t[(y + dy) * w + x + dx];
              lo = math.min(lo, v);
              hi = math.max(hi, v);
            }
          }
          expect(out[y * w + x], inInclusiveRange(lo - 1e-4, hi + 1e-4));
        }
      }
    });

    test('unknown pixels stay unknown and do not spread', () {
      final Float32List t = Float32List(w * h)..fillRange(0, w * h, 20);
      t[5 * w + 5] = double.nan;
      final Float32List out = filter(t);
      expect(out[5 * w + 5], isNaN);
      expect(out[5 * w + 6], 20);
      expect(out[6 * w + 6], 20);
    });
  });

  group('levels', () {
    Float32List at(NoiseFiltering level, Float32List t) =>
        Float32List.fromList(NoiseFilter().apply(t, w, h, 0, level: level));

    test('normal smooths clearly more than light', () {
      final Float32List t = noisy(0.065);
      final double light = spread(at(NoiseFiltering.light, t)) / spread(t);
      final double normal = spread(at(NoiseFiltering.normal, t)) / spread(t);
      expect(spread(at(NoiseFiltering.off, t)), spread(t));
      expect(light, inInclusiveRange(0.35, 0.6));
      expect(normal, lessThan(light - 0.1));
    });

    test('normal still keeps an edge of 0.5 °C', () {
      final Float32List t = noisy(
        0.065,
        base: (int x, int y) => x < 32 ? 20 : 20.5,
      );
      final Float32List out = at(NoiseFiltering.normal, t);
      double left = 0;
      double right = 0;
      for (int y = 0; y < h; y++) {
        left += out[y * w + 31];
        right += out[y * w + 32];
      }
      expect(left / h, closeTo(20, 0.05));
      expect(right / h, closeTo(20.5, 0.05));
    });
  });

  test('fast path matches the plain rule on every pixel', () {
    final Float32List t = noisy(0.12, seed: 7);
    t[3 * w + 3] = double.nan;
    t[0] = double.nan;
    t[20 * w + 20] = 21;
    t[21 * w + 40] = 20.35;
    final Float32List out = filter(t);
    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final double c = t[y * w + x];
        final List<double> nb = <double>[
          for (int dy = -1; dy <= 1; dy++)
            for (int dx = -1; dx <= 1; dx++)
              if (dx != 0 || dy != 0)
                t[(y + dy).clamp(0, h - 1) * w + (x + dx).clamp(0, w - 1)],
        ];
        final List<double> similar = <double>[
          c,
          for (final double v in nb)
            if ((v - c).abs() <= 0.15) v,
        ];
        double want;
        if (c.isNaN) {
          want = double.nan;
        } else if (similar.length >= 3) {
          want = similar.reduce((double a, double b) => a + b) / similar.length;
        } else if (nb.any((double v) => v.isNaN)) {
          want = c;
        } else {
          nb.sort();
          final double median = (nb[3] + nb[4]) / 2;
          want = (c - median).abs() < 0.4 ? median : c;
        }
        if (want.isNaN) {
          expect(out[y * w + x], isNaN, reason: '($x, $y)');
        } else {
          expect(out[y * w + x], closeTo(want, 1e-4), reason: '($x, $y)');
        }
      }
    }
  });

  group('noise estimate', () {
    test('proportional to the grain, deaf to a smooth gradient', () {
      // Mean of the smaller half of |pixel - 4-neighbour mean| is about
      // 0.363 sigma for independent noise.
      expect(estimateNoise(noisy(0.07), w, h), closeTo(0.0254, 0.003));
      expect(
        estimateNoise(noisy(0.07, base: (int x, int y) => 20 + 0.1 * x), w, h),
        closeTo(0.0254, 0.003),
      );
      expect(estimateNoise(noisy(0.14), w, h), closeTo(0.0508, 0.005));
    });

    test(
      'threshold is about 0.15 °C on P2 Pro-like grain, follows the floor',
      () {
        final NoiseFilter f = NoiseFilter();
        expect(f.threshold, isNull);
        f.apply(noisy(0.06), w, h, 0);
        expect(f.threshold, closeTo(0.15, 0.02));
        // A second of busy frames (motion, texture) barely raises it.
        for (int i = 0; i < 10; i++) {
          f.apply(noisy(0.2, seed: i + 2), w, h, 0.1);
        }
        expect(f.threshold, lessThan(0.185));
        // Quiet frames bring it down within a few seconds.
        for (int i = 0; i < 30; i++) {
          f.apply(noisy(0.035, seed: i + 20), w, h, 0.1);
        }
        expect(f.threshold, closeTo(0.089, 0.01));
        f.reset();
        expect(f.threshold, isNull);
      },
    );

    test('threshold stays within its limits', () {
      final NoiseFilter f = NoiseFilter();
      f.apply(Float32List(w * h)..fillRange(0, w * h, 20), w, h, 0);
      expect(f.threshold, NoiseFilter.minThreshold);
      f.reset();
      f.apply(noisy(1), w, h, 0);
      expect(f.threshold, NoiseFilter.maxThreshold);
    });
  });
}
