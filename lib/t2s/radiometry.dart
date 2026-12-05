// Emissivity and atmosphere correction, shared by both camera families.
//
// The radiation reaching the camera comes from the object (emissivity x
// transmission), from the surroundings reflected by the object
// ((1 - emissivity) x transmission) and from the air in between
// (1 - transmission). With radiation taken as proportional to T^4, solving
// for the object gives its temperature. The atmosphere formula is the one
// IR-Py-Thermal uses for Xtherm cameras.

import 'dart:math' as math;
import 'dart:typed_data';

import 't2s_frame.dart';

/// Share of the radiation that passes [distance] metres of air at [airC] °C
/// and relative [humidity] (0..1).
double atmosphericTransmittance(double humidity, double airC, double distance) {
  const double kAtm = 1.9;
  final double nsqd = -math.sqrt(distance);
  final double sqw = math.sqrt(_waterVapour(humidity, airC));
  const double a1 = 0.006569;
  const double a2 = 0.01262;
  const double b1 = -0.002276;
  const double b2 = -0.00667;
  return kAtm * math.exp(nsqd * (a1 + b1 * sqw)) +
      (1.0 - kAtm) * math.exp(nsqd * (a2 + b2 * sqw));
}

// Water vapour coefficient from relative humidity and air temperature.
double _waterVapour(double h, double tAtm) {
  const double h1 = 1.5587;
  const double h2 = 0.06939;
  const double h3 = -2.7816e-4;
  const double h4 = 6.8455e-7;
  return h *
      math.exp(h1 + h2 * tAtm + h3 * tAtm * tAtm + h4 * tAtm * tAtm * tAtm);
}

/// What the camera looks at and through: the object's emissivity, the
/// temperature of the surroundings it reflects, and the air in between.
class SceneParameters {
  const SceneParameters({
    required this.emissivity,
    required this.reflectedC,
    required this.airC,
    required this.humidity,
    required this.distance,
  });

  final double emissivity;
  final double reflectedC;
  final double airC;

  /// Relative humidity, 0..1.
  final double humidity;

  /// Metres.
  final double distance;

  double get transmittance =>
      atmosphericTransmittance(humidity, airC, distance);

  /// The object's temperature (°C) for [apparentC], the temperature a
  /// perfect emitter right in front of the camera would need to send the
  /// same radiation. NaN when no object temperature fits.
  double objectTemperature(double apparentC) =>
      _objectTemperature(apparentC, transmittance);

  double _objectTemperature(double apparentC, double atm) {
    final double total = math.pow(apparentC + kZeroCelsius, 4).toDouble();
    final double fromSurroundings =
        (1.0 - emissivity) *
            atm *
            math.pow(reflectedC + kZeroCelsius, 4).toDouble() +
        (1.0 - atm) * math.pow(airC + kZeroCelsius, 4).toDouble();
    final double base = (total - fromSurroundings) / (emissivity * atm);
    return base < 0 || base.isNaN
        ? double.nan
        : math.pow(base, 0.25).toDouble() - kZeroCelsius;
  }

  /// Linear temperature count (see [linearCountFor]) of the object for each
  /// raw Tiny1-C value (apparent temperature in 1/64 K), so a frame is
  /// corrected with one lookup per pixel.
  Uint16List tiny1cCountTable() {
    final double atm = transmittance;
    final Uint16List table = Uint16List(65536);
    for (int raw = 0; raw < table.length; raw++) {
      final double t = _objectTemperature(raw / 64.0 - kZeroCelsius, atm);
      table[raw] = t.isNaN ? 0 : linearCountFor(t);
    }
    return table;
  }
}
