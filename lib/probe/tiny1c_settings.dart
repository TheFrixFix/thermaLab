import 'package:shared_preferences/shared_preferences.dart';

import '../t2s/radiometry.dart';
import 'camera_connection.dart';
import 'probe_state.dart';

/// One value the temperatures are corrected for, with its default.
enum MeasurementParam {
  /// 0.01..1.
  emissivity(0.95),

  /// Metres.
  distance(1),

  /// °C.
  reflectedTemp(20),

  /// °C.
  airTemp(20),

  /// Relative, 0..1.
  humidity(0.5);

  const MeasurementParam(this.defaultValue);

  final double defaultValue;
}

/// Measurement parameters of Tiny1-C cameras. The module streams apparent
/// temperatures and ignores its own measurement parameters for them, so
/// the app keeps the values in the preferences and corrects every frame
/// itself, through a lookup table it hands to [CameraConnection].
class Tiny1cSettings {
  Tiny1cSettings({required this.state, required this.connection}) {
    _updateTable();
  }

  final ProbeState state;
  final CameraConnection connection;

  final Map<MeasurementParam, double> values = <MeasurementParam, double>{
    for (final MeasurementParam p in MeasurementParam.values) p: p.defaultValue,
  };

  static String _key(MeasurementParam p) => 'tiny1cMeasurement.${p.name}';

  void loadPreferences(SharedPreferences prefs) {
    for (final MeasurementParam p in MeasurementParam.values) {
      values[p] = prefs.getDouble(_key(p)) ?? p.defaultValue;
    }
    _updateTable();
  }

  /// Sets one value; [commit] false while a slider is dragged, so only the
  /// shown value changes.
  Future<void> set(
    MeasurementParam p,
    double value, {
    bool commit = true,
  }) async {
    values[p] = value;
    if (commit) {
      _updateTable();
      state.log('Measurement: ${p.name} ${value.toStringAsFixed(2)}');
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_key(p), value);
    }
    state.notify();
  }

  /// Back to the defaults.
  Future<void> reset() async {
    for (final MeasurementParam p in MeasurementParam.values) {
      values[p] = p.defaultValue;
    }
    _updateTable();
    state.log('Measurement: defaults');
    state.notify();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    for (final MeasurementParam p in MeasurementParam.values) {
      await prefs.remove(_key(p));
    }
  }

  void _updateTable() {
    connection.tiny1cCountTable = SceneParameters(
      emissivity: values[MeasurementParam.emissivity]!,
      reflectedC: values[MeasurementParam.reflectedTemp]!,
      airC: values[MeasurementParam.airTemp]!,
      humidity: values[MeasurementParam.humidity]!,
      distance: values[MeasurementParam.distance]!,
    ).tiny1cCountTable();
  }
}
