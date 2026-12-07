// Pins the display AGC (scale and printed numbers) in display_agc.dart.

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
      // 4 °C scene, 10 °C span: 6 °C spare, 10 % of it below.
      final (double lo, double hi) = DisplayAgc().update(
        20,
        24,
        dt,
        still,
        minSpan: 10,
      );
      expect(lo, closeTo(19.4, 1e-9));
      expect(hi, closeTo(29.4, 1e-9));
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

    test('the normal speed and two numbers a second are the defaults', () {
      final AgcParams p = AgcParams.fromSettings(ScaleSpeed.normal, 2);
      const AgcParams d = AgcParams();
      expect(p.tauGrow, d.tauGrow);
      expect(p.tauShrink, d.tauShrink);
      expect(p.readoutRate, d.readoutRate);
      expect(p.scaleRate, d.scaleRate);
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

    test('a moved spot prints its new reading at once', () {
      // Left half 20 °C, right half 60 °C; one number per second.
      double now = 0;
      final FrameProcessor p = FrameProcessor(clock: () => now);
      void frame((int, int) at) {
        now += dt;
        p.process(
          tinyFrame(16, 8, (int x, int y) => linearCountFor(x < 8 ? 20 : 60)),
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
          agc: const AgcParams(readoutRate: 1),
          spots: <int, (int, int)>{7: at},
        );
      }

      for (int i = 0; i < 10; i++) {
        frame((2, 4));
      }
      expect(p.printedSpots[7], closeTo(20, 0.1));
      frame((13, 4));
      expect(p.printedSpots[7], closeTo(60, 0.1));
      // And it doesn't average the old spot in at the next change.
      for (int i = 0; i < 30; i++) {
        frame((13, 4));
      }
      expect(p.printedSpots[7], closeTo(60, 0.1));
    });

    test('switching from a fixed scale to auto prints the scale at once', () {
      // 16x8 ramp, auto scale 19.95..26.35 °C. The fixed one lies within
      // the catch-up error (5 % of the span) of it, so only a fresh entry
      // shows the auto scale at once.
      double now = 0;
      final FrameProcessor p = FrameProcessor(clock: () => now);
      void frame({required bool fixed}) {
        now += dt;
        p.process(
          tinyFrame(16, 8, (int x, int y) => 1200 + y * 16 + x),
          settings: v1,
          correction: null,
          anchorToModel: true,
          flatField: null,
          flatFieldEnabled: false,
          point: null,
          displaySource: DisplaySource.temperature,
          scale: (fixedScale: fixed, fixedMin: 20, fixedMax: 26.2, minSpan: 0),
          agc: const AgcParams(scaleRate: 1),
        );
      }

      for (int i = 0; i < 5; i++) {
        frame(fixed: true);
      }
      expect((p.printedScaleLow, p.printedScaleHigh), (20.0, 26.2));
      frame(fixed: false);
      expect(p.printedScaleLow, closeTo(19.95, 1e-4));
      expect(p.printedScaleHigh, closeTo(26.35, 1e-4));
    });

    test('an inverted fixed scale runs on auto and prints at its rate', () {
      // Fixed min above max: the scale falls back to auto, so its printed
      // ends must hold between updates like any auto scale instead of
      // following every frame.
      double now = 0;
      final FrameProcessor p = FrameProcessor(clock: () => now);
      void frame(int shift) {
        now += dt;
        p.process(
          tinyFrame(16, 8, (int x, int y) => 1200 + y * 16 + x + shift),
          settings: v1,
          correction: null,
          anchorToModel: true,
          flatField: null,
          flatFieldEnabled: false,
          point: null,
          displaySource: DisplaySource.temperature,
          scale: (fixedScale: true, fixedMin: 40, fixedMax: 30, minSpan: 0),
          agc: const AgcParams(deadband: 0, scaleRate: 1),
        );
      }

      frame(0);
      final (double, double) first = (p.printedScaleLow, p.printedScaleHigh);
      expect(first.$1, closeTo(19.95, 1e-4));
      for (int i = 1; i <= 3; i++) {
        frame(i);
      }
      expect(p.scaleLow, greaterThan(first.$1));
      expect((p.printedScaleLow, p.printedScaleHigh), first);
    });
  });

  group('PrintedNumbers', () {
    test('a readout changes at most rate times per second, to the mean', () {
      double now = 0;
      final PrintedNumbers n = PrintedNumbers(clock: () => now);
      expect(n.update(#a, 20, 2), 20); // the first value shows at once
      now = 0.2;
      expect(n.update(#a, 21, 2), 20);
      now = 0.4;
      expect(n.update(#a, 22, 2), 20);
      now = 0.5;
      expect(n.update(#a, 23, 2), 22); // mean of 21, 22, 23
      // Each key is printed on its own.
      expect(n.update(#b, 5, 2), 5);
    });

    test('without averaging the latest value is printed', () {
      double now = 0;
      final PrintedNumbers n = PrintedNumbers(clock: () => now);
      n.update(#a, 20, 2, average: false);
      now = 0.3;
      expect(n.update(#a, 30, 2, average: false), 20);
      now = 0.5;
      expect(n.update(#a, 25, 2, average: false), 25);
    });

    test('a value too far from the printed one shows at once', () {
      double now = 0;
      final PrintedNumbers n = PrintedNumbers(clock: () => now);
      n.update(#a, 30, 2, average: false, maxError: 0.5);
      now = 0.1;
      expect(n.update(#a, 30.4, 2, average: false, maxError: 0.5), 30);
      now = 0.2;
      expect(n.update(#a, 31, 2, average: false, maxError: 0.5), 31);
      // The wait starts again from the jump.
      now = 0.6;
      expect(n.update(#a, 31.3, 2, average: false, maxError: 0.5), 31);
      now = 0.75;
      expect(n.update(#a, 31.3, 2, average: false, maxError: 0.5), 31.3);
    });

    test('NaN shows at once, and so does the first value after it', () {
      double now = 0;
      final PrintedNumbers n = PrintedNumbers(clock: () => now);
      n.update(#a, 20, 2);
      now = 0.1;
      expect(n.update(#a, double.nan, 2).isNaN, isTrue);
      now = 0.2;
      expect(n.update(#a, 21, 2), 21);
    });

    test('averaging calms noise', () {
      double now = 0;
      final PrintedNumbers n = PrintedNumbers(clock: () => now);
      final math.Random rnd = math.Random(1);
      double sq = 0;
      int shown = 0;
      for (int i = 0; i < 500; i++) {
        now = i * dt;
        final double v = n.update(#a, 30 + (rnd.nextDouble() - 0.5), 2);
        if (i > 25) {
          sq += (v - 30) * (v - 30);
          shown++;
        }
      }
      // Input rms of ±0.5 uniform ≈ 0.29; 12 or 13 frames per mean.
      expect(math.sqrt(sq / shown), lessThan(0.29 / 2));
    });
  });
}
