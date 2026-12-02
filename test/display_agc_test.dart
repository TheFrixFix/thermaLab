// Pins the display AGC (colour scale and readout filters) in display_agc.dart.

import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:t2s_thermal/probe/display_agc.dart';
import 'package:t2s_thermal/probe/frame_processor.dart';
import 'package:t2s_thermal/t2s/t2s_frame.dart' show linearCountFor;

import 'frame_processor_test.dart' show autoScale, tinyFrame, v1;

const double dt = 0.04; // 25 fps

void main() {
  group('DisplayAgc', () {
    const AgcParams still = AgcParams(deadband: 0);

    test('first frame jumps to the target, padded', () {
      expect(DisplayAgc().update(20, 30, dt, still, pad: 0.5), (19.5, 30.5));
    });

    test('minimum span puts the spare room mostly above', () {
      // 4 °C scene, 10 °C span: 6 °C spare, 20 % of it below.
      final (double lo, double hi) = DisplayAgc().update(
        20,
        24,
        dt,
        still,
        minSpan: 10,
      );
      expect(lo, closeTo(18.8, 1e-9));
      expect(hi, closeTo(28.8, 1e-9));
      // Wider than the span: unchanged.
      expect(DisplayAgc().update(10, 40, dt, still, minSpan: 10), (
        10.0,
        40.0,
      ));
    });

    test('grows faster than it shrinks', () {
      const AgcParams p = AgcParams(deadband: 0, tauGrow: 0.3, tauShrink: 0.9);
      final DisplayAgc up = DisplayAgc()..update(20, 30, dt, p);
      final DisplayAgc down = DisplayAgc()..update(20, 30, dt, p);
      for (int i = 0; i < 8; i++) {
        up.update(20, 40, dt, p); // 0.32 s
        down.update(20, 25, dt, p);
      }
      final double upShare = (up.high - 30) / 10;
      final double downShare = (30 - down.high) / 5;
      expect(upShare, closeTo(1 - math.exp(-0.32 / 0.3), 1e-9));
      expect(downShare, closeTo(1 - math.exp(-0.32 / 0.9), 1e-9));
    });

    test('deadband ignores small changes', () {
      const AgcParams p = AgcParams(deadband: 0.5);
      final DisplayAgc r = DisplayAgc()..update(20, 30, dt, p);
      for (int i = 0; i < 100; i++) {
        r.update(20 + (i.isEven ? 0.3 : -0.3), 30.4, dt, p);
      }
      expect((r.low, r.high), (20.0, 30.0));
    });
  });

  group('Readout', () {
    test('one-euro calms noise but follows a step', () {
      const AgcParams p = AgcParams();
      final Readout r = Readout();
      final math.Random rnd = math.Random(1);
      double sq = 0;
      for (int i = 0; i < 250; i++) {
        final double v = r.update(30 + (rnd.nextDouble() - 0.5), dt, p);
        if (i > 50) sq += (v - 30) * (v - 30);
      }
      final double rms = math.sqrt(sq / 199);
      expect(rms, lessThan(0.29 / 2)); // input rms of ±0.5 uniform ≈ 0.29
      for (int i = 0; i < 25; i++) {
        r.update(40, dt, p);
      }
      expect(r.value, greaterThan(39));
    });

    test('NaN passes through and restarts', () {
      final Readout r = Readout();
      const AgcParams p = AgcParams();
      r.update(20, dt, p);
      expect(r.update(double.nan, dt, p).isNaN, isTrue);
      expect(r.update(30, dt, p), 30);
    });
  });

  test('boxExtremes finds the hottest and coldest 3x3 mean', () {
    // 6x5 at 100, one hot pixel of 1000 at (1,1), cold 3x3 block at (4,3).
    final List<int> c = List<int>.filled(30, 100);
    c[1 * 6 + 1] = 1000;
    for (int y = 2; y < 5; y++) {
      for (int x = 3; x < 6; x++) {
        c[y * 6 + x] = 10;
      }
    }
    final b = boxExtremes(c, 6, 5);
    expect(b.maxCount, (8 * 100 + 1000) ~/ 9);
    expect(b.maxIndex, 1 * 6 + 1);
    expect(b.minIndex, 3 * 6 + 4);
    expect(b.minCount, 10);
  });

  group('FrameProcessor with display AGC', () {
    /// Runs [frames] frames of [count] through a processor with [agc].
    FrameProcessor runFrames(
      int w,
      int h,
      int Function(int x, int y) count,
      AgcParams agc, {
      int frames = 10,
    }) {
      double now = 0;
      final FrameProcessor p = FrameProcessor(clock: () => now);
      for (int i = 0; i < frames; i++) {
        now += dt;
        p.process(
          tinyFrame(w, h, count),
          settings: v1,
          correction: null,
          anchorToModel: true,
          flatField: null,
          flatFieldEnabled: false,
          point: null,
          displaySource: DisplaySource.temperature,
          scale: (
            fixedScale: false,
            fixedMin: autoScale.fixedMin,
            fixedMax: autoScale.fixedMax,
            minSpan: 0,
          ),
          agc: agc,
          spots: <int, (int, int)>{7: (0, 0)},
        );
      }
      return p;
    }

    bool hotPatch(int x, int y, int cx, int cy) =>
        (x - cx).abs() <= 1 && (y - cy).abs() <= 1;

    test('scale contains the hottest and coldest readings', () {
      // 16x8 ramp, 20.00 .. 26.35 °C, a 3x3 hot patch of 40 °C.
      final FrameProcessor p = runFrames(16, 8, (int x, int y) {
        if (hotPatch(x, y, 8, 4)) return linearCountFor(40);
        return 1200 + y * 16 + x;
      }, const AgcParams());
      final FrameStats s = p.stats!;
      expect(s.hottest, (8, 4));
      expect(s.minTemp, greaterThanOrEqualTo(p.scaleLow));
      expect(s.maxTemp, lessThanOrEqualTo(p.scaleHigh));
      expect(p.spotTemps.keys, <int>[7]);
      expect(p.spotTemps[7], closeTo(20.25, 1e-6)); // clamped 3x3 at the corner
    });
  });
}
