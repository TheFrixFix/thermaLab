import 'package:flutter_test/flutter_test.dart';
import 'package:t2s_thermal/render/geometry.dart';

void main() {
  test('quarter turn moves the top-left corner to the top-right', () {
    expect(sensorToDisplay(0, 0, 1), (1.0, 0.0));
    expect(sensorToDisplay(1, 0, 1), (1.0, 1.0));
  });

  test('display and sensor mappings are inverse for every rotation', () {
    for (int turns = 0; turns < 4; turns++) {
      for (final (double, double) p in <(double, double)>[
        (0.1, 0.2),
        (0.9, 0.3),
        (0.5, 0.5),
      ]) {
        final (double a, double b) = sensorToDisplay(p.$1, p.$2, turns);
        final (double u, double v) = displayToSensor(a, b, turns);
        expect(u, closeTo(p.$1, 1e-12), reason: 'turns $turns');
        expect(v, closeTo(p.$2, 1e-12), reason: 'turns $turns');
        final (double ma, double mb) = sensorToDisplay(
          p.$1,
          p.$2,
          turns,
          mirror: true,
        );
        expect(ma, closeTo(1 - a, 1e-12));
        expect(mb, closeTo(b, 1e-12));
        final (double mu, double mv) = displayToSensor(
          ma,
          mb,
          turns,
          mirror: true,
        );
        expect(mu, closeTo(p.$1, 1e-12));
        expect(mv, closeTo(p.$2, 1e-12));
      }
    }
  });

  test('display orientation turns the overlays, not the picture', () {
    // The screen shows the reading-orientation drawing turned by the
    // display orientation; the picture must end up as image rotation and
    // mirror alone would put it.
    for (final bool mirror in <bool>[false, true]) {
      for (int image = 0; image < 4; image++) {
        for (int display = 0; display < 4; display++) {
          final int turns = pictureTurns(image, display, mirror: mirror);
          for (final (double, double) p in <(double, double)>[
            (0.1, 0.2),
            (0.8, 0.3),
          ]) {
            final (double a, double b) = sensorToDisplay(
              p.$1,
              p.$2,
              turns,
              mirror: mirror,
            );
            final (double sa, double sb) = sensorToDisplay(a, b, display);
            final (double ea, double eb) = sensorToDisplay(
              p.$1,
              p.$2,
              image,
              mirror: mirror,
            );
            final String why = 'image $image display $display mirror $mirror';
            expect(sa, closeTo(ea, 1e-12), reason: why);
            expect(sb, closeTo(eb, 1e-12), reason: why);
          }
        }
      }
    }
  });

  test('display orientation turns against the tilt of the phone', () {
    expect(displayTurnsForTilt(0, 0), 0);
    expect(displayTurnsForTilt(90, 0), 3); // left side up: turn back left
    expect(displayTurnsForTilt(180, 0), 2);
    expect(displayTurnsForTilt(270, 0), 1); // right side up
    expect(displayTurnsForTilt(350, 1), 0);
  });

  test('display orientation holds near the 45° boundary', () {
    expect(displayTurnsForTilt(50, 0), 0);
    expect(displayTurnsForTilt(60, 0), 3);
    expect(displayTurnsForTilt(40, 3), 3);
    expect(displayTurnsForTilt(30, 3), 0);
    expect(displayTurnsForTilt(315, 0), 0);
    expect(displayTurnsForTilt(-1, 2), 2); // lying flat
  });
}
