import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'display_agc.dart';
import 'native_agc.dart';

/// Temporary development state for tuning the display AGC (colour scale and
/// readouts): the parameters (persisted), the camera's own picture as a
/// baseline and the recorder for step tests. Remove once the behaviour is
/// settled and the chosen parameters are fixed in [AgcParams].
class AgcLab {
  AgcLab({required this.notify});

  final void Function() notify;

  static const String _prefsKey = 'devDisplayAgc';

  AgcParams params = const AgcParams();

  /// Show the camera's own (Tiny1-C) picture instead of the app's.
  bool showNativePicture = false;

  /// Compare with the camera's picture every frame (while the tuning panel
  /// is open or a recording runs).
  bool panelOpen = false;
  bool get measuring => panelOpen || recorder.recording;

  /// Latest comparison with the camera's picture, null for Xtherm cameras.
  NativeAgcSample? native;

  final AgcRecorder recorder = AgcRecorder();

  void load(SharedPreferences prefs) {
    final String? json = prefs.getString(_prefsKey);
    if (json == null) return;
    try {
      params = AgcParams.fromJson(
        jsonDecode(json) as Map<String, dynamic>,
      );
    } catch (_) {
      params = const AgcParams();
    }
  }

  Future<void> setParams(AgcParams p) async {
    params = p;
    notify();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode(p.toJson()));
  }

  void setShowNativePicture(bool value) {
    showNativePicture = value;
    notify();
  }

  void startRecording() {
    recorder.start();
    notify();
  }

  /// Writes the recording to the app's external files folder (reachable
  /// with adb pull) or, failing that, its documents folder.
  Future<File> stopRecording() async {
    Directory? base;
    try {
      base = await getExternalStorageDirectory();
    } catch (_) {}
    base ??= await getApplicationDocumentsDirectory();
    final File file = await recorder.stop(
      Directory('${base.path}/agc'),
      jsonEncode(params.toJson()),
    );
    notify();
    return file;
  }
}
