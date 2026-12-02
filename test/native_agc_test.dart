// Pins the point test sampling in native_agc.dart.

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:t2s_thermal/probe/native_agc.dart';
import 'package:t2s_thermal/t2s/t2s_frame.dart';
import 'package:t2s_thermal/t2s/temperature_model.dart';

void main() {
  const int w = 8;
  const int h = 6;
  // Every pixel 25 °C on the linear (Tiny1-C) scale.
  final Uint16List counts = Uint16List(w * h)
    ..fillRange(0, w * h, linearCountFor(25));
  final TemperatureTable table = TemperatureTable.linear(
    const ModelSettings(revision: HardwareRevision.v1),
  );
  // Grey palette: level i -> (i, i, i).
  final Uint32List grey = Uint32List.fromList(<int>[
    for (int i = 0; i < 256; i++) 0xFF000000 | (i << 16) | (i << 8) | i,
  ]);

  test('samples temperature, scale level and both brightnesses', () {
    // Camera picture: Y = 100 everywhere (YUY2, Y at even bytes).
    final Uint8List raw = Uint8List(w * h * 4);
    for (int i = 0; i < w * h; i++) {
      raw[i * 2] = 100;
      raw[i * 2 + 1] = 128;
    }
    final PointSample s = samplePoint(
      rawBytes: raw,
      counts: counts,
      table: table,
      w: w,
      h: h,
      at: (0, 0),
      lo: 20,
      hi: 30,
      palette: grey,
    );
    expect(s.temp, closeTo(25, 1e-6));
    expect(s.cameraY, 100);
    expect(s.appLevel, 128); // (25 - 20) / 10 * 255 = 127.5, rounded
    expect(s.appLuma, closeTo(128, 1e-6));
  });

  test('without a camera picture the brightness is NaN', () {
    final PointSample s = samplePoint(
      rawBytes: null,
      counts: counts,
      table: table,
      w: w,
      h: h,
      at: (4, 3),
      lo: 25,
      hi: 26,
      palette: grey,
    );
    expect(s.cameraY.isNaN, isTrue);
    expect(s.appLevel, 0);
  });

  test('fixed points lie inside the sensor', () {
    for (final TestPoint p in fixedTestPoints(256, 192)) {
      expect(p.x, inInclusiveRange(0, 255));
      expect(p.y, inInclusiveRange(0, 191));
    }
    expect(fixedTestPoints(256, 192).first, (name: 'm', x: 128, y: 96));
  });
}
