// Pins the colour scale smoothing and readout filters in auto_range.dart.

import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:t2s_thermal/probe/auto_range.dart';
import 'package:t2s_thermal/probe/frame_processor.dart';
import 'package:t2s_thermal/t2s/t2s_frame.dart' show linearCountFor;

import 'frame_processor_test.dart' show autoScale, tinyFrame, v1;

const double dt = 0.04; // 25 fps

void main() {
  group('AutoRange', () {
    test('legacy jumps to the target and keeps the minimum span', () {
      final AutoRange r = AutoRange();
      expect(r.update(20, 24, dt, AutoRangeParams.legacy, minSpan: 10), (
        17.0,
        27.0,
      ));
      expect(r.update(10, 40, dt, AutoRangeParams.legacy, minSpan: 10), (
        10.0,
        40.0,
      ));
    });

    test('headroom widens the target on both sides', () {
      final (double lo, double hi) = AutoRange().update(
        20,
        30,
        dt,
        const AutoRangeParams(headroomFraction: 0.1, headroomAbs: 0.5),
      );
      expect(lo, closeTo(18.5, 1e-9));
      expect(hi, closeTo(31.5, 1e-9));
    });

    test('expands faster than it contracts', () {
      const AutoRangeParams p = AutoRangeParams(
        headroomFraction: 0,
        headroomAbs: 0,
        deadband: 0,
        tauExpand: 0.5,
        tauContract: 3,
      );
      final AutoRange up = AutoRange()..update(20, 30, dt, p);
      final AutoRange down = AutoRange()..update(20, 30, dt, p);
      for (int i = 0; i < 25; i++) {
        up.update(20, 40, dt, p); // 1 s
        down.update(20, 25, dt, p);
      }
      final double upShare = (up.high - 30) / 10;
      final double downShare = (30 - down.high) / 5;
      expect(upShare, greaterThan(0.8));
      expect(downShare, lessThan(0.5));
      expect(downShare, greaterThan(0));
    });

    test('spring does not overshoot', () {
      const AutoRangeParams p = AutoRangeParams(
        headroomFraction: 0,
        headroomAbs: 0,
        deadband: 0,
      );
      final AutoRange r = AutoRange()..update(20, 30, dt, p);
      for (int i = 0; i < 250; i++) {
        r.update(20, 40, dt, p);
        expect(r.high, lessThanOrEqualTo(40 + 1e-9));
      }
      expect(r.high, closeTo(40, 0.05));
    });

    test('deadband ignores small changes', () {
      const AutoRangeParams p = AutoRangeParams(
        headroomFraction: 0,
        headroomAbs: 0,
        deadband: 0.5,
      );
      final AutoRange r = AutoRange()..update(20, 30, dt, p);
      for (int i = 0; i < 100; i++) {
        r.update(20 + (i.isEven ? 0.3 : -0.3), 30.4, dt, p);
      }
      expect((r.low, r.high), (20.0, 30.0));
    });

    test('snapOutside jumps when a reading leaves the scale', () {
      const AutoRangeParams p = AutoRangeParams(
        headroomFraction: 0,
        headroomAbs: 1,
        snapOutside: true,
      );
      final AutoRange r = AutoRange()..update(20, 30, dt, p);
      r.update(20, 30.5, dt, p); // inside the headroom: glides
      expect(r.high, lessThan(31.5));
      r.update(20, 35, dt, p);
      expect(r.high, 36.0);
    });
  });

  group('Readout', () {
    test('one-euro calms noise but follows a step', () {
      const AutoRangeParams p = AutoRangeParams();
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
      const AutoRangeParams p = AutoRangeParams(readout: ReadoutFilter.ema);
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

  group('FrameProcessor with smoothing', () {
    test('scale contains the hottest and coldest readings', () {
      double now = 0;
      final FrameProcessor p = FrameProcessor(clock: () => now);
      // 16x8 ramp, 20.00 .. 26.35 °C, one hot pixel of 40 °C.
      for (int i = 0; i < 10; i++) {
        now += dt;
        p.process(
          tinyFrame(16, 8, (int x, int y) {
            if (x == 8 && y == 4) return linearCountFor(40);
            return 1200 + y * 16 + x;
          }),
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
          smoothing: const AutoRangeParams(readout: ReadoutFilter.none),
          spots: <int, (int, int)>{7: (0, 0)},
        );
      }
      final FrameStats s = p.stats!;
      expect(s.hottest, (8, 4));
      expect(s.minTemp, greaterThanOrEqualTo(p.scaleLow));
      expect(s.maxTemp, lessThanOrEqualTo(p.scaleHigh));
      expect(p.spotTemps.keys, <int>[7]);
      expect(p.spotTemps[7], closeTo(20.25, 1e-6)); // clamped 3x3 at the corner
    });
  });
}
