import 'package:shared_preferences/shared_preferences.dart';

import '../t2s/tiny1c_commands.dart';
import 'camera_connection.dart';
import 'probe_state.dart';

/// Measurement parameters and image processing of Tiny1-C cameras. The
/// camera forgets them when unplugged, so the values the user chose are
/// kept in the preferences and sent on every connect; the values shown
/// are read back from the camera.
class Tiny1cSettings {
  Tiny1cSettings({required this.state, required this.connection});

  final ProbeState state;
  final CameraConnection connection;

  /// Sent on connect unless the user chose another emissivity.
  static const double defaultEmissivity = 0.95;

  /// Values the user chose.
  final Map<Tiny1cProp, double> _chosen = <Tiny1cProp, double>{};

  /// Values as the camera reports them; empty when no Tiny1-C is connected.
  final Map<Tiny1cProp, double> values = <Tiny1cProp, double>{};

  static String _key(Tiny1cProp p) => 'tiny1c.${p.name}';

  void loadPreferences(SharedPreferences prefs) {
    for (final Tiny1cProp p in Tiny1cProp.values) {
      final double? v = prefs.getDouble(_key(p));
      if (v != null) _chosen[p] = v;
    }
  }

  /// After connecting: sends the chosen values, then reads all back.
  Future<void> apply() async {
    final Map<Tiny1cProp, double> send = <Tiny1cProp, double>{
      Tiny1cProp.emissivity: defaultEmissivity,
      ..._chosen,
    };
    for (final MapEntry<Tiny1cProp, double> e in send.entries) {
      try {
        await connection.tiny1c.write(e.key, e.value);
      } catch (err) {
        state.log('Tiny1-C: setting ${e.key.name} failed: $err');
      }
    }
    values.clear();
    for (final Tiny1cProp p in Tiny1cProp.values) {
      try {
        values[p] = await connection.tiny1c.read(p);
      } catch (err) {
        state.log('Tiny1-C: reading ${p.name} failed: $err');
      }
    }
    state.log(
      'Tiny1-C: ${values.entries.map((MapEntry<Tiny1cProp, double> e) => '${e.key.name} ${_format(e.value)}').join(', ')}',
    );
    state.notify();
  }

  /// Sets one value; [commit] false while a slider is dragged, so only the
  /// shown value changes.
  Future<void> set(Tiny1cProp p, double value, {bool commit = true}) async {
    values[p] = value;
    state.notify();
    if (!commit) return;
    _chosen[p] = value;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_key(p), value);
    try {
      await connection.tiny1c.write(p, value);
      values[p] = await connection.tiny1c.read(p);
      state.log('Tiny1-C: ${p.name} ${_format(values[p]!)}');
    } catch (err) {
      state.log('Tiny1-C: setting ${p.name} failed: $err');
    }
    state.notify();
  }

  /// Forgets the camera's values (on disconnect).
  void clear() => values.clear();

  static String _format(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(3);
}
