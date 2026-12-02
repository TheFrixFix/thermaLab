import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'display_agc.dart';
import 'native_agc.dart';
import 'raw_recorder.dart';

/// Temporary development state for tuning the display AGC (colour scale and
/// readouts): the parameters (persisted), the camera's own picture as a
/// baseline and the recorder for step tests. Remove once the behaviour is
/// settled and the chosen parameters are fixed in [AgcParams].
class AgcLab {
  AgcLab({required this.notify});

  final void Function() notify;

  static const String _prefsKey = 'devDisplayAgc2';

  AgcParams params = const AgcParams();

  /// Show the camera's own (Tiny1-C) picture instead of the app's.
  bool showNativePicture = false;

  /// Compare with the camera's picture every frame (while the tuning panel
  /// is open or a recording runs).
  bool panelOpen = false;
  bool get measuring =>
      panelOpen ||
      recorder.recording ||
      pointRecorder.recording ||
      rawRecorder.recording;

  /// Draw the point test's fixed spots on the image, to aim the camera.
  /// They are always drawn while a recording runs.
  bool showTestPoints = false;

  /// Running recordings, for the badge on the main screen, e.g.
  /// "REC raw, points 12 s"; null when none runs.
  String? get recordingBadge {
    final List<String> kinds = <String>[
      if (rawRecorder.recording) 'raw',
      if (pointRecorder.recording) 'points',
      if (recorder.recording) 'step',
    ];
    if (kinds.isEmpty) return null;
    final double s = <double>[
      if (rawRecorder.recording) rawRecorder.seconds,
      if (pointRecorder.recording) pointRecorder.seconds,
      if (recorder.recording) recorder.seconds,
    ].reduce((double a, double b) => a > b ? a : b);
    return 'REC ${kinds.join(', ')} ${s.toStringAsFixed(0)} s';
  }

  /// Latest comparison with the camera's picture, null for Xtherm cameras.
  NativeAgcSample? native;

  final AgcRecorder recorder = AgcRecorder();
  final PointRecorder pointRecorder = PointRecorder();
  final RawRecorder rawRecorder = RawRecorder();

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

  void setShowTestPoints(bool value) {
    showTestPoints = value;
    notify();
  }

  void startRecording() {
    recorder.start();
    notify();
  }

  void setRawFps(double fps) {
    rawRecorder.maxFps = fps;
    notify();
  }

  /// Starts a raw frame recording; [info] describes camera and display.
  Future<void> startRawRecording(Map<String, Object?> info) async {
    await rawRecorder.start(await _folder(), <String, Object?>{
      ...info,
      'agcParams': params.toJson(),
    });
    notify();
  }

  Future<Directory> stopRawRecording() async {
    final Directory dir = await rawRecorder.stop();
    notify();
    return dir;
  }

  void startPointTest() {
    pointRecorder.start();
    notify();
  }

  Future<File> stopPointTest() async {
    final File file = await pointRecorder.stop(
      await _folder(),
      jsonEncode(params.toJson()),
    );
    notify();
    return file;
  }

  /// The app's external files folder (reachable with adb pull) or, failing
  /// that, its documents folder.
  static Future<Directory> _folder() async {
    Directory? base;
    try {
      base = await getExternalStorageDirectory();
    } catch (_) {}
    base ??= await getApplicationDocumentsDirectory();
    return Directory('${base.path}/agc');
  }

  /// Writes the recording to the app's external files folder (reachable
  /// with adb pull) or, failing that, its documents folder.
  Future<File> stopRecording() async {
    final File file = await recorder.stop(
      await _folder(),
      jsonEncode(params.toJson()),
    );
    notify();
    return file;
  }
}
