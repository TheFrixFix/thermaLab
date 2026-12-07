import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

import '../render/geometry.dart' as geometry;
import '../render/palette.dart';
import '../render/scene_layout.dart';
import '../render/sharpen.dart';
import '../t2s/temperature_unit.dart';
import 'display_agc.dart';
import 'frame_processor.dart';
import 'noise_filter.dart';

/// Display settings (how the picture and its overlays look) and their
/// preferences. Shared by the settings sheet and the web remote through
/// [apply].
class ViewSettings {
  ViewSettings({required this.notify, required this.setAutoShutter});

  /// Tells listeners that a setting changed.
  final void Function() notify;

  /// `autoShutter` is listed with the display settings for the web remote
  /// but belongs to the shutter control.
  final Future<void> Function(bool value) setAutoShutter;

  DisplaySource displaySource = DisplaySource.temperature;
  Palette palette = Palette.iron;

  /// Clockwise quarter turns of the camera picture on the phone screen,
  /// set to match how the camera is attached. Turns only the picture.
  int quarterTurns = 1;

  /// Smallest temperature span the scale is stretched over, so a
  /// uniform scene does not turn into colourful sensor noise.
  double minSpan = defaultMinSpan;
  static const double defaultMinSpan = 5;

  /// How fast the automatic scale follows the scene.
  ScaleSpeed scaleSpeed = ScaleSpeed.normal;

  /// How many times per second the numbers on screen may change.
  double numberRate = defaultNumberRate;
  static const double defaultNumberRate = 2;

  /// Fixed scale instead of following the scene.
  bool fixedScale = false;
  double fixedMin = 15;
  double fixedMax = 40;

  /// Limits of the fixed range, and the least it spans: a range whose
  /// ends meet or cross would not be used (the scale falls back to auto).
  static const double fixedLimitLow = -20;
  static const double fixedLimitHigh = 200;
  static const double fixedMinWidth = 0.5;

  /// Unit temperatures are shown and exported in. Settings stay in °C.
  TemperatureUnit temperatureUnit = TemperatureUnit.celsius;

  /// Which overlay elements are shown and where clock and scale sit.
  SceneLayout layout = const SceneLayout();

  /// Display orientation: clockwise quarter turns of the clock, scale,
  /// marker labels and button icons on the phone screen, for holding the
  /// phone sideways. The picture stays where [quarterTurns] puts it, like
  /// the preview of a phone camera app. Follows the phone's tilt while
  /// [autoViewTurns] is on, otherwise the user's choice.
  int get viewTurns => autoViewTurns ? _sensedViewTurns : _chosenViewTurns;
  int _chosenViewTurns = 0;
  int _sensedViewTurns = 0;

  /// Display orientation follows how the phone is held. On by default.
  bool autoViewTurns = true;

  /// Turns of the whole app on the phone: upside down Android turns the
  /// app; sideways it stays portrait and only the overlays turn.
  int get appTurns => viewTurns == 2 ? 2 : 0;

  /// Turns the viewer applies on screen to what is drawn in the reading
  /// orientation, after Android has turned the app by [appTurns].
  int get screenTurns => (viewTurns - appTurns) % 4;

  /// Turns of the picture in the reading orientation, the one the overlays
  /// are upright in. Photos, videos and the stream are drawn this way; the
  /// screen shows the same drawing turned by [viewTurns], which puts the
  /// picture back at [quarterTurns].
  int get pictureTurns =>
      geometry.pictureTurns(quarterTurns, viewTurns, mirror: mirror);

  /// Outline around marker labels: 0 shadow only, 1 normal, 2 thick.
  int labelOutline = 1;

  /// Look of the scale and, for the simple one, where its unit sits.
  ScaleStyle scaleStyle = ScaleStyle.detailed;
  ScaleUnit scaleUnit = ScaleUnit.side;

  /// Apply the lens shading correction, if one was measured.
  bool flatFieldEnabled = true;

  /// Flip the thermal image horizontally (after rotation).
  bool mirror = false;

  /// How strongly [NoiseFilter] smooths the picture's grain; measurements
  /// stay unfiltered.
  NoiseFiltering noiseFiltering = NoiseFiltering.normal;

  /// Edge sharpening of the picture, like the camera's own crisp look.
  /// Medium by default: its noise threshold and overshoot limit keep it
  /// close to the measured picture.
  Sharpening sharpening = Sharpening.medium;

  ScaleOptions get scale => (
    fixedScale: fixedScale,
    fixedMin: fixedMin,
    fixedMax: fixedMax,
    minSpan: minSpan,
  );

  /// The display AGC as set by the user.
  AgcParams get agc => AgcParams.fromSettings(scaleSpeed, numberRate);

  /// Reads the saved settings; the caller notifies.
  void load(SharedPreferences prefs) {
    quarterTurns = prefs.getInt('quarterTurns') ?? 1;
    minSpan = prefs.getDouble('minSpan') ?? defaultMinSpan;
    scaleSpeed = enumByName(
      ScaleSpeed.values,
      prefs.getString('scaleSpeed'),
      ScaleSpeed.normal,
    );
    numberRate = prefs.getDouble('numberRate') ?? defaultNumberRate;
    fixedScale = prefs.getBool('fixedScale') ?? false;
    fixedMin = prefs.getDouble('fixedMin') ?? 15;
    fixedMax = prefs.getDouble('fixedMax') ?? 40;
    temperatureUnit = enumByName(
      TemperatureUnit.values,
      prefs.getString('temperatureUnit'),
      TemperatureUnit.celsius,
    );
    final String? layoutJson = prefs.getString('layout');
    final int? oldCorner = prefs.getInt('timestampCorner');
    layout = layoutJson != null
        ? SceneLayout.fromJson(jsonDecode(layoutJson) as Map<String, dynamic>)
        : (oldCorner != null
              ? SceneLayout.fromTimestampCorner(oldCorner)
              : const SceneLayout());
    labelOutline = prefs.getInt('labelOutline') ?? 1;
    scaleStyle = enumByName(
      ScaleStyle.values,
      prefs.getString('scaleStyle'),
      ScaleStyle.detailed,
    );
    scaleUnit = enumByName(
      ScaleUnit.values,
      prefs.getString('scaleUnit'),
      ScaleUnit.side,
    );
    mirror = prefs.getBool('mirror') ?? false;
    noiseFiltering = enumByName(
      NoiseFiltering.values,
      prefs.getString('noiseFiltering'),
      NoiseFiltering.normal,
    );
    sharpening = enumByName(
      Sharpening.values,
      prefs.getString('sharpening'),
      Sharpening.medium,
    );
    _chosenViewTurns = prefs.getInt('viewTurns') ?? 0;
    autoViewTurns = prefs.getBool('autoViewTurns') ?? true;
    flatFieldEnabled = prefs.getBool('flatFieldEnabled') ?? true;
    final String? paletteName = prefs.getString('palette');
    palette = Palette.all.firstWhere(
      (Palette p) => p.name == paletteName,
      orElse: () => Palette.iron,
    );
  }

  /// Display settings shared with the web remote.
  Map<String, Object> toMap({
    required bool autoShutter,
    required bool flatFieldCalibrated,
  }) => <String, Object>{
    'palette': palette.name,
    'quarterTurns': quarterTurns,
    'pictureTurns': pictureTurns,
    'minSpan': minSpan,
    'scaleSpeed': scaleSpeed.name,
    'numberRate': numberRate,
    'fixedScale': fixedScale,
    'fixedMin': fixedMin,
    'fixedMax': fixedMax,
    'temperatureUnit': temperatureUnit.name,
    'layout': layout.toJson(),
    'labelOutline': labelOutline,
    'scaleStyle': scaleStyle.name,
    'scaleUnit': scaleUnit.name,
    'autoShutter': autoShutter,
    'mirror': mirror,
    'noiseFiltering': noiseFiltering.name,
    'sharpening': sharpening.name,
    'sharpenAmount': sharpening.amount,
    'sharpenNoiseFloor': sharpenNoiseFloor,
    'flatField': flatFieldEnabled,
    'flatFieldCalibrated': flatFieldCalibrated,
  };

  /// Applies one display setting by name (from the settings page or the
  /// web remote) and persists it. Unknown keys are ignored.
  Future<void> apply(String key, Object? value) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    double? asDouble() => value is num ? value.toDouble() : null;
    int? asInt() => value is num ? value.round() : null;
    switch (key) {
      case 'palette':
        final Palette? p = Palette.all
            .where((Palette p) => p.name == value)
            .firstOrNull;
        if (p != null) await setPalette(p);
        return;
      case 'quarterTurns':
        final int? v = asInt();
        if (v == null) return;
        quarterTurns = v % 4;
        await prefs.setInt('quarterTurns', quarterTurns);
      case 'minSpan':
        final double? v = asDouble();
        if (v == null) return;
        minSpan = v.clamp(0, 50).toDouble();
        await prefs.setDouble('minSpan', minSpan);
      case 'scaleSpeed':
        await setScaleSpeed(enumByName(ScaleSpeed.values, value, scaleSpeed));
        return;
      case 'numberRate':
        final double? v = asDouble();
        if (v != null) await setNumberRate(v.clamp(0.5, 10).toDouble());
        return;
      case 'fixedScale':
        if (value is! bool) return;
        fixedScale = value;
        await prefs.setBool('fixedScale', value);
      case 'fixedMin':
        final double? v = asDouble();
        if (v == null || !v.isFinite) return;
        // Stays below the upper end, which the web remote cannot see while
        // a number is typed.
        fixedMin = math.max(
          fixedLimitLow,
          math.min(v, fixedMax - fixedMinWidth),
        );
        await prefs.setDouble('fixedMin', fixedMin);
      case 'fixedMax':
        final double? v = asDouble();
        if (v == null || !v.isFinite) return;
        fixedMax = math.min(
          fixedLimitHigh,
          math.max(v, fixedMin + fixedMinWidth),
        );
        await prefs.setDouble('fixedMax', fixedMax);
      case 'temperatureUnit':
        temperatureUnit = enumByName(
          TemperatureUnit.values,
          value,
          temperatureUnit,
        );
        await prefs.setString('temperatureUnit', temperatureUnit.name);
      case 'layout':
        if (value is! Map) return;
        await setLayout(
          SceneLayout.fromJson(Map<String, dynamic>.from(value), layout),
        );
        return;
      case 'labelOutline':
        final int? v = asInt();
        if (v == null) return;
        labelOutline = v.clamp(0, 2);
        await prefs.setInt('labelOutline', labelOutline);
      case 'scaleStyle':
        scaleStyle = enumByName(ScaleStyle.values, value, scaleStyle);
        await prefs.setString('scaleStyle', scaleStyle.name);
      case 'scaleUnit':
        scaleUnit = enumByName(ScaleUnit.values, value, scaleUnit);
        await prefs.setString('scaleUnit', scaleUnit.name);
      case 'autoShutter':
        if (value is bool) await setAutoShutter(value);
        return;
      case 'flatField':
        if (value is! bool) return;
        flatFieldEnabled = value;
        await prefs.setBool('flatFieldEnabled', value);
      case 'viewTurns':
        final int? v = asInt();
        if (v == null) return;
        _chosenViewTurns = v % 4;
        await prefs.setInt('viewTurns', _chosenViewTurns);
      case 'autoViewTurns':
        if (value is! bool) return;
        // Starts from what is shown until the sensor reports a tilt, so an
        // old reading (or a phone lying flat) does not turn the display.
        // Switched off, it keeps what is shown: nothing turns until the user
        // picks another orientation.
        if (value && !autoViewTurns) _sensedViewTurns = _chosenViewTurns;
        if (!value && autoViewTurns) {
          _chosenViewTurns = _sensedViewTurns;
          await prefs.setInt('viewTurns', _chosenViewTurns);
        }
        autoViewTurns = value;
        await prefs.setBool('autoViewTurns', value);
      case 'mirror':
        if (value is! bool) return;
        mirror = value;
        await prefs.setBool('mirror', value);
      case 'noiseFiltering':
        noiseFiltering = enumByName(
          NoiseFiltering.values,
          value,
          noiseFiltering,
        );
        await prefs.setString('noiseFiltering', noiseFiltering.name);
      case 'sharpening':
        sharpening = enumByName(Sharpening.values, value, sharpening);
        await prefs.setString('sharpening', sharpening.name);
      default:
        return;
    }
    notify();
  }

  /// Changes the overlay layout; [persist] false while dragging.
  Future<void> setLayout(SceneLayout value, {bool persist = true}) async {
    layout = value;
    notify();
    if (!persist) return;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString('layout', jsonEncode(value.toJson()));
  }

  Future<void> setMinSpan(double value) async {
    minSpan = value;
    notify();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('minSpan', value);
  }

  Future<void> setScaleSpeed(ScaleSpeed value) async {
    scaleSpeed = value;
    notify();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString('scaleSpeed', value.name);
  }

  Future<void> setNumberRate(double value) async {
    numberRate = value;
    notify();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('numberRate', value);
  }

  void setDisplaySource(DisplaySource source) {
    displaySource = source;
    notify();
  }

  Future<void> setPalette(Palette p) async {
    palette = p;
    notify();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString('palette', p.name);
  }

  /// The display orientation for the phone's current tilt, used while
  /// [autoViewTurns] is on. Not saved: it is sensed again on the next start.
  void setSensedViewTurns(int turns) {
    if (turns % 4 == _sensedViewTurns) return;
    _sensedViewTurns = turns % 4;
    if (autoViewTurns) notify();
  }

  Future<void> rotate() async {
    quarterTurns = (quarterTurns + 1) % 4;
    notify();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setInt('quarterTurns', quarterTurns);
  }
}
