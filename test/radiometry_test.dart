import 'package:flutter_test/flutter_test.dart';
import 'package:t2s_thermal/t2s/radiometry.dart';
import 'package:t2s_thermal/t2s/t2s_frame.dart';

SceneParameters scene({
  double emissivity = 0.95,
  double reflectedC = 20,
  double airC = 20,
  double humidity = 0.5,
  double distance = 1,
}) => SceneParameters(
  emissivity: emissivity,
  reflectedC: reflectedC,
  airC: airC,
  humidity: humidity,
  distance: distance,
);

void main() {
  test('a perfect emitter right in front of the camera is not changed', () {
    final SceneParameters s = scene(emissivity: 1, distance: 0);
    expect(s.transmittance, closeTo(1, 1e-9));
    expect(s.objectTemperature(60), closeTo(60, 1e-9));
  });

  test('lower emissivity raises a hot object and lowers a cold one', () {
    final SceneParameters s = scene(emissivity: 0.5);
    expect(s.objectTemperature(60), greaterThan(80));
    expect(s.objectTemperature(0), lessThan(-15));
  });

  test('an object at the reflected temperature reads the same at any '
      'emissivity', () {
    for (final double e in <double>[0.3, 0.6, 0.95]) {
      expect(
        scene(emissivity: e, distance: 0).objectTemperature(20),
        closeTo(20, 1e-6),
      );
    }
  });

  test('air absorbs a little over distance', () {
    expect(scene(distance: 1).transmittance, inInclusiveRange(0.97, 1));
    expect(
      scene(distance: 20).transmittance,
      lessThan(scene(distance: 1).transmittance),
    );
  });

  test('the Tiny1-C table maps raw values to corrected counts', () {
    final SceneParameters s = scene(emissivity: 0.5);
    final List<int> table = s.tiny1cCountTable();
    final int raw = ((60 + kZeroCelsius) * 64).round();
    expect(
      table[raw],
      linearCountFor(s.objectTemperature(raw / 64 - kZeroCelsius)),
    );
    expect(table[0], 0);
  });
}
