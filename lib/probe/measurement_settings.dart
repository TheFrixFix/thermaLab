import 'package:shared_preferences/shared_preferences.dart';

import '../t2s/radiometry.dart';
import '../t2s/t2s_commands.dart';
import '../t2s/t2s_frame.dart';
import 'camera_connection.dart';
import 'probe_state.dart';

/// The values temperatures are corrected for, with their default and the
/// range the app accepts, from the sliders or the web remote.
enum MeasurementParam {
  /// Fraction.
  emissivity(0.95, 0.1, 1),

  /// Metres; whole metres on Xtherm cameras.
  distance(1, 0, 20),

  /// °C.
  reflectedTemp(20, -20, 100),

  /// °C.
  airTemp(20, -20, 60),

  /// Relative, 0..1.
  humidity(0.5, 0, 1);

  const MeasurementParam(this.defaultValue, this.min, this.max);

  final double defaultValue;
  final double min;
  final double max;
}

/// The values temperatures are corrected for (emissivity, surroundings,
/// air), for both camera families, which keep them in different places:
///
/// - Xtherm cameras store them and send them with every frame, and the
///   temperature model reads them from there. Changes are written to the
///   camera and saved, so other apps see them too.
/// - Tiny1-C modules stream apparent temperatures and ignore their own
///   values for them, so the app keeps the values in the preferences and
///   corrects every frame through a lookup table it hands to
///   [CameraConnection].
class MeasurementSettings {
  MeasurementSettings({required this.state, required this.connection}) {
    _updateTable();
  }

  final ProbeState state;
  final CameraConnection connection;

  /// Tiny1-C values.
  final Map<MeasurementParam, double> _tiny1c = <MeasurementParam, double>{
    for (final MeasurementParam p in MeasurementParam.values) p: p.defaultValue,
  };

  /// Xtherm values set here but not yet seen in a frame, with when they
  /// were set; shown instead of the frame's until it reports them.
  final Map<MeasurementParam, (double, DateTime)> _pending =
      <MeasurementParam, (double, DateTime)>{};

  static String _key(MeasurementParam p) => 'tiny1cMeasurement.${p.name}';

  bool get _xtherm => connection.family == CameraFamily.xtherm;

  /// Current values; empty until an Xtherm camera has sent a frame.
  Map<MeasurementParam, double> get values {
    if (!_xtherm) return _tiny1c;
    final T2sMetadata? meta = connection.frame?.meta;
    if (meta == null) return const <MeasurementParam, double>{};
    final Map<MeasurementParam, double> v = <MeasurementParam, double>{
      MeasurementParam.emissivity: meta.emissivity,
      MeasurementParam.distance: meta.distance.toDouble(),
      MeasurementParam.reflectedTemp: meta.reflectedTemp,
      MeasurementParam.airTemp: meta.airTemp,
      MeasurementParam.humidity: meta.humidity,
    };
    final DateTime now = DateTime.now();
    _pending.removeWhere(
      (MeasurementParam p, (double, DateTime) e) =>
          (v[p]! - e.$1).abs() < 0.01 ||
          now.difference(e.$2) > const Duration(seconds: 3),
    );
    for (final MapEntry<MeasurementParam, (double, DateTime)> e
        in _pending.entries) {
      v[e.key] = e.value.$1;
    }
    return v;
  }

  /// [values] as last checked by [checkFrame].
  Map<MeasurementParam, double> _shown = const <MeasurementParam, double>{};

  /// Called for every camera frame. Xtherm values arrive with the frames
  /// and set values expire unannounced, so this notifies when the values
  /// differ from the last check; frames alone do not rebuild the settings.
  void checkFrame() {
    final Map<MeasurementParam, double> v = values;
    final bool same =
        v.length == _shown.length &&
        v.entries.every(
          (MapEntry<MeasurementParam, double> e) => _shown[e.key] == e.value,
        );
    if (same) return;
    _shown = Map<MeasurementParam, double>.of(v);
    state.notify();
  }

  void loadPreferences(SharedPreferences prefs) {
    for (final MeasurementParam p in MeasurementParam.values) {
      _tiny1c[p] = prefs.getDouble(_key(p)) ?? p.defaultValue;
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
    if (!value.isFinite) return;
    value = value.clamp(p.min, p.max).toDouble();
    if (_xtherm) {
      if (p == MeasurementParam.distance) value = value.roundToDouble();
      _pending[p] = (value, DateTime.now());
      if (commit) await _writeXtherm(<MeasurementParam, double>{p: value});
      state.notify();
      return;
    }
    _tiny1c[p] = value;
    if (commit) {
      _updateTable();
      state.log('Measurement: ${p.name} ${value.toStringAsFixed(2)}');
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_key(p), value);
    }
    state.notify();
  }

  /// Back to the defaults, for the connected camera.
  Future<void> reset() async {
    final Map<MeasurementParam, double> defaults = <MeasurementParam, double>{
      for (final MeasurementParam p in MeasurementParam.values)
        p: p.defaultValue,
    };
    if (_xtherm) {
      final DateTime now = DateTime.now();
      for (final MapEntry<MeasurementParam, double> e in defaults.entries) {
        _pending[e.key] = (e.value, now);
      }
      await _writeXtherm(defaults);
      state.notify();
      return;
    }
    _tiny1c.addAll(defaults);
    _updateTable();
    state.log('Measurement: defaults');
    state.notify();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    for (final MeasurementParam p in MeasurementParam.values) {
      await prefs.remove(_key(p));
    }
  }

  /// Writes [values] into the camera's parameter area and saves them.
  Future<void> _writeXtherm(Map<MeasurementParam, double> values) async {
    for (final MapEntry<MeasurementParam, double> e in values.entries) {
      final List<int> words = switch (e.key) {
        MeasurementParam.emissivity => encodeFloat(
          T2sParameter.emissivity,
          e.value,
        ),
        MeasurementParam.distance => encodeUint16(
          T2sParameter.distance,
          e.value.round(),
        ),
        MeasurementParam.reflectedTemp => encodeFloat(
          T2sParameter.reflectedTemp,
          e.value,
        ),
        MeasurementParam.airTemp => encodeFloat(T2sParameter.airTemp, e.value),
        MeasurementParam.humidity => encodeFloat(
          T2sParameter.humidity,
          e.value,
        ),
      };
      bool ok = true;
      for (final int w in words) {
        ok &= connection.sendCommand(w, e.key.name, quiet: true);
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      state.log(
        'Measurement: ${e.key.name} ${e.value.toStringAsFixed(2)} '
        '${ok ? 'sent' : 'FAILED'}',
      );
    }
    connection.sendCommand(T2sCommand.saveParameters, 'save parameters');
  }

  void _updateTable() {
    connection.tiny1cCountTable = SceneParameters(
      emissivity: _tiny1c[MeasurementParam.emissivity]!,
      reflectedC: _tiny1c[MeasurementParam.reflectedTemp]!,
      airC: _tiny1c[MeasurementParam.airTemp]!,
      humidity: _tiny1c[MeasurementParam.humidity]!,
      distance: _tiny1c[MeasurementParam.distance]!,
    ).tiny1cCountTable();
  }
}
