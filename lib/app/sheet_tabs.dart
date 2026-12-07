import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:share_plus/share_plus.dart';

import '../capture/capture_service.dart';
import '../overlay/overlay_engine.dart';
import '../overlay/overlay_feature.dart';
import '../overlay/visible_camera.dart';
import '../probe/display_agc.dart' show ScaleSpeed;
import '../probe/probe_controller.dart';
import '../probe/noise_filter.dart' show NoiseFiltering;
import '../probe/probe_page.dart';
import '../probe/view_settings.dart' show ViewSettings;
import '../render/palette.dart';
import '../render/scene_layout.dart';
import '../render/sharpen.dart';
import '../t2s/t2s_frame.dart' show CameraFamily;
import 'display_turned.dart';
import 'measurement_sliders.dart';
import 'overlay_calibration_page.dart';
import 'settings_sheet.dart';

const Color _gold = Color(0xFFD4A84B);
const Color _control = Color(0xFF2A2A2E);
const Color _controlLine = Color(0xFF3A3A40);

/// The app version, asked for once.
final Future<PackageInfo> _packageInfo = PackageInfo.fromPlatform();

/// The controls of one tab of the [SettingsSheet], or of the Corrections
/// page inside the Camera tab. Every change applies at once and shows in
/// the picture above. Rebuilds when settings change (the controller's
/// stateTick, capture, CSV log, camera overlay), not for every frame.
class SheetTabContent extends StatelessWidget {
  const SheetTabContent({
    super.key,
    required this.tab,
    required this.corrections,
    required this.controller,
    required this.capture,
    required this.overlay,
    required this.onCorrections,
    required this.onArrange,
  });

  final SheetTab tab;
  final bool corrections;
  final ProbeController controller;
  final CaptureService capture;
  final OverlayEngine overlay;
  final ValueChanged<bool> onCorrections;
  final VoidCallback onArrange;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        controller.stateTick,
        capture,
        capture.csv,
        overlay.camera,
      ]),
      builder: (BuildContext context, _) {
        final List<Widget> items = switch (tab) {
          SheetTab.look => _look(),
          SheetTab.scale => _scale(),
          SheetTab.camera when corrections => _corrections(),
          SheetTab.camera => _camera(context),
          SheetTab.record => _record(context),
          SheetTab.live => _live(context),
          SheetTab.more => _more(context),
        };
        return ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: <Widget>[for (final Widget w in items) Peekable(child: w)],
        );
      },
    );
  }

  /// Shows the error of [task] in a snackbar, also when the sheet has
  /// been closed meanwhile.
  Future<void> _report(BuildContext context, Future<String?> task) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final String? error = await task;
    if (error != null) {
      messenger.showSnackBar(SnackBar(content: Text(error)));
    }
  }

  List<Widget> _look() {
    final ProbeController c = controller;
    final SceneLayout l = c.layout;
    void layout(SceneLayout v) => c.setLayout(v);
    return <Widget>[
      const _Sub('Palette'),
      _PaletteCards(c),
      const _Sub('Image elements'),
      _Pad(
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: <Widget>[
            SheetChip(
              icon: Icons.schedule,
              label: 'Clock',
              on: l.showClock,
              onTap: () => layout(l.copyWith(showClock: !l.showClock)),
            ),
            SheetChip(
              icon: Icons.thermostat,
              label: 'Scale',
              on: l.showScale,
              onTap: () => layout(l.copyWith(showScale: !l.showScale)),
            ),
            SheetChip(
              icon: Icons.add,
              label: 'Centre',
              on: l.showCentre,
              onTap: () => layout(l.copyWith(showCentre: !l.showCentre)),
            ),
            SheetChip(
              icon: Icons.change_history,
              label: 'Hottest',
              on: l.showHottest,
              onTap: () => layout(l.copyWith(showHottest: !l.showHottest)),
            ),
            SheetChip(
              icon: Icons.details,
              label: 'Coldest',
              on: l.showColdest,
              onTap: () => layout(l.copyWith(showColdest: !l.showColdest)),
            ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: _gold,
            side: const BorderSide(color: _gold),
          ),
          onPressed: c.streaming && c.image != null && !c.calibrationPending
              ? onArrange
              : null,
          icon: const Icon(Icons.open_with, size: 18),
          label: const Text('Move clock and scale'),
        ),
      ),
      const _Sub('Noise filter'),
      _Pad(
        _Seg<NoiseFiltering>(
          values: <(NoiseFiltering, String)>[
            for (final NoiseFiltering v in NoiseFiltering.values) (v, v.label),
          ],
          selected: c.noiseFiltering,
          onSelect: (NoiseFiltering v) =>
              c.applySetting('noiseFiltering', v.name),
        ),
      ),
      const _Note(
        'Smooths the grain of the picture. Measured temperatures stay '
        'unfiltered.',
      ),
      const _Sub('Sharpen edges'),
      _Pad(
        _Seg<Sharpening>(
          values: <(Sharpening, String)>[
            for (final Sharpening v in Sharpening.values) (v, v.label),
          ],
          selected: c.sharpening,
          onSelect: (Sharpening v) => c.applySetting('sharpening', v.name),
        ),
      ),
      const _Note(
        'Filter to make outlines crisper. Slightly less accurate image.',
      ),
      const _Sub('Orientation'),
      _Pad(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                child: _Card(
                  title: 'Image',
                  note: 'Turns the camera picture relative to the phone',
                  children: <Widget>[
                    _Turns(
                      value: c.quarterTurns,
                      onSelect: (int v) => c.applySetting('quarterTurns', v),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: <Widget>[
                        const Expanded(
                          child: Text('Mirror', style: TextStyle(fontSize: 13)),
                        ),
                        Switch(
                          value: c.mirror,
                          onChanged: (bool v) => c.applySetting('mirror', v),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _Card(
                  title: 'Display',
                  note: 'Turns labels and buttons',
                  children: <Widget>[
                    // Greyed out while the phone sets the orientation.
                    _Turns(
                      value: c.viewTurns,
                      onSelect: c.autoViewTurns
                          ? null
                          : (int v) => c.applySetting('viewTurns', v),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: <Widget>[
                        const Expanded(
                          child: Text(
                            'Auto rotation',
                            style: TextStyle(fontSize: 13),
                          ),
                        ),
                        Switch(
                          value: c.autoViewTurns,
                          onChanged: (bool v) =>
                              c.applySetting('autoViewTurns', v),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      const _Sub('Label outline'),
      _Pad(
        _Seg<int>(
          values: const <(int, String)>[
            (0, 'Shadow'),
            (1, 'Normal'),
            (2, 'Thick'),
          ],
          selected: c.labelOutline,
          onSelect: (int v) => c.applySetting('labelOutline', v),
        ),
      ),
    ];
  }

  List<Widget> _scale() {
    final ProbeController c = controller;
    return <Widget>[
      const _Sub('Temperature unit'),
      _Pad(
        _Seg<TemperatureUnit>(
          values: <(TemperatureUnit, String)>[
            for (final TemperatureUnit u in TemperatureUnit.values)
              (u, u.symbol),
          ],
          selected: c.temperatureUnit,
          onSelect: (TemperatureUnit v) =>
              c.applySetting('temperatureUnit', v.name),
        ),
      ),
      const _Rule(),
      const _Sub('Range'),
      _Pad(
        _Seg<bool>(
          values: const <(bool, String)>[
            (false, 'Auto range'),
            (true, 'Fixed range'),
          ],
          selected: c.fixedScale,
          onSelect: (bool v) => c.applySetting('fixedScale', v),
        ),
      ),
      if (c.fixedScale)
        _FixedRange(c)
      else ...<Widget>[
        const _Sub('Auto adjustment speed'),
        const _Note(
          'How quickly the colours adjust when something hotter or colder '
          'comes into view or leaves it.',
        ),
        _Pad(
          _Seg<ScaleSpeed>(
            values: const <(ScaleSpeed, String)>[
              (ScaleSpeed.calm, 'Calm'),
              (ScaleSpeed.normal, 'Normal'),
              (ScaleSpeed.fast, 'Fast'),
            ],
            selected: c.scaleSpeed,
            onSelect: c.setScaleSpeed,
          ),
        ),
      ],
      const _Rule(),
      const _Sub('Scale style'),
      _Pad(
        _Seg<ScaleStyle>(
          values: const <(ScaleStyle, String)>[
            (ScaleStyle.detailed, 'Detailed'),
            (ScaleStyle.simple, 'Simple'),
          ],
          selected: c.scaleStyle,
          onSelect: (ScaleStyle v) => c.applySetting('scaleStyle', v.name),
        ),
      ),
      if (c.scaleStyle == ScaleStyle.simple) ...<Widget>[
        const _Sub('Scale unit position'),
        _Pad(
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (final (ScaleUnit v, String name)
                  in const <(ScaleUnit, String)>[
                    (ScaleUnit.side, 'Beside'),
                    (ScaleUnit.above, 'Above'),
                    (ScaleUnit.below, 'Below'),
                    (ScaleUnit.inPills, 'With limits'),
                    (ScaleUnit.hidden, 'None'),
                  ])
                SheetChip(
                  label: name,
                  on: c.scaleUnit == v,
                  onTap: () => c.applySetting('scaleUnit', v.name),
                ),
            ],
          ),
        ),
      ],
      const _Rule(),
      const _Sub('Text update rate'),
      const _Note(
        'How many times per second the temperatures on the picture and the '
        'scale\'s numbers update.',
      ),
      _Pad(
        _Seg<double>(
          values: const <(double, String)>[
            (1, '1 / s'),
            (2, '2 / s'),
            (5, '5 / s'),
          ],
          selected: c.numberRate,
          onSelect: c.setNumberRate,
        ),
      ),
      // Rarely needed, so folded away at the end.
      if (!c.fixedScale) _MinimumSpan(c),
    ];
  }

  List<Widget> _camera(BuildContext context) {
    final ProbeController c = controller;
    final bool ready = c.streaming && c.measurementValues.isNotEmpty;
    return <Widget>[
      if (c.streaming)
        ListTile(
          leading: const Icon(Icons.videocam_outlined),
          title: Text(c.cameraName),
          subtitle: Text(
            c.family == CameraFamily.tiny1c
                ? 'Tiny1-C protocol, in-camera shutter correction'
                : 'Xtherm protocol, hardware revision '
                      '${c.settings.revision.name.toUpperCase()}',
          ),
        ),
      ListTile(
        leading: const Icon(Icons.tune),
        title: const Text('Corrections'),
        subtitle: Text(
          ready
              ? measurementSummary(c)
              : 'Emissivity, distance, surroundings and air',
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: ready ? () => onCorrections(true) : null,
      ),
      const _Sub('Shutter and lens shading'),
      SwitchListTile(
        title: const Text('Automatic shutter'),
        subtitle: const Text(
          'Re-calibrates on its own as the camera warms up.',
        ),
        value: c.autoShutter,
        onChanged: c.setAutoShutter,
      ),
      SwitchListTile(
        title: const Text('Lens shading correction'),
        subtitle: Text(
          c.flatField == null
              ? 'Not measured yet'
              : 'Evens out warmer edges and a cooler centre',
        ),
        value: c.flatFieldEnabled && c.flatField != null,
        onChanged: c.flatField == null
            ? null
            : (bool v) => c.applySetting('flatField', v),
      ),
      ListTile(
        title: const Text('Measure lens shading'),
        subtitle: const Text(
          'Point the camera at an evenly warm surface first',
        ),
        trailing: const Icon(Icons.blur_circular),
        onTap: c.streaming && !c.busy
            ? () => measureLensShading(context, c)
            : null,
      ),
      if (c.flatField != null)
        ListTile(
          title: const Text('Remove lens shading correction'),
          leading: const Icon(Icons.restart_alt),
          onTap: c.resetFlatField,
        ),
    ];
  }

  List<Widget> _record(BuildContext context) {
    return <Widget>[
      const _Sub('Video'),
      SwitchListTile(
        secondary: Icon(capture.recordAudio ? Icons.mic : Icons.mic_off),
        title: const Text('Record sound'),
        subtitle: const Text(
          'Adds the microphone to videos. Asks for the microphone '
          'permission when switched on. Also on the mic button next to '
          'VIDEO.',
        ),
        value: capture.recordAudio,
        // A running video keeps the sound setting it started with.
        onChanged: capture.recording
            ? null
            : (bool on) => _report(context, capture.setRecordAudio(on)),
      ),
      const _Sub('Temperature log'),
      SwitchListTile(
        title: const Text('CSV logging'),
        subtitle: const Text(
          'Adds a CSV record/pause button. Logs hottest, coldest, centre '
          'and measurement points over time.',
        ),
        value: capture.csv.enabled,
        onChanged: capture.csv.setEnabled,
      ),
      _Reveal(
        visible: capture.csv.enabled,
        children: <Widget>[
          const _Sub('Log interval'),
          _Pad(
            _Seg<double>(
              values: const <(double, String)>[
                (0.5, '0.5 s'),
                (1, '1 s'),
                (5, '5 s'),
                (10, '10 s'),
              ],
              selected: capture.csv.interval,
              onSelect: capture.csv.setInterval,
            ),
          ),
        ],
      ),
    ];
  }

  List<Widget> _live(BuildContext context) {
    final String? url = capture.streamUrl;
    return <Widget>[
      SwitchListTile(
        title: const Text('Live view in the browser'),
        subtitle: const Text(
          'Anyone in the same Wi-Fi can open the address. No password.',
        ),
        value: capture.streaming,
        onChanged: (bool on) => _report(context, capture.setStreaming(on)),
      ),
      if (capture.streaming) ...<Widget>[
        ListTile(
          title: SelectableText(
            url ?? 'No Wi-Fi address found',
            style: const TextStyle(fontFamily: 'monospace'),
          ),
          subtitle: Text(
            '${capture.liveServer.viewerCount} viewer(s) connected',
          ),
          trailing: url == null
              ? null
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    IconButton(
                      tooltip: 'Copy',
                      icon: const Icon(Icons.copy),
                      onPressed: () =>
                          Clipboard.setData(ClipboardData(text: url)),
                    ),
                    IconButton(
                      tooltip: 'Share',
                      icon: const Icon(Icons.share),
                      onPressed: () => SharePlus.instance.share(
                        ShareParams(
                          uri: Uri.parse(url),
                          subject: 'Thermal camera live view',
                        ),
                      ),
                    ),
                  ],
                ),
        ),
        SwitchListTile(
          title: const Text('Allow remote control'),
          subtitle: const Text(
            'Viewers can set measurement points, trigger the shutter, take '
            'photos, record videos and change display settings. Files are '
            'saved on this phone.',
          ),
          value: capture.remoteControl,
          onChanged: capture.setRemoteControl,
        ),
        const _Sub('Frame rate'),
        _Pad(
          _Seg<int>(
            values: const <(int, String)>[
              (5, '5'),
              (10, '10'),
              (15, '15'),
              (25, '25 fps'),
            ],
            selected: capture.streamFps,
            onSelect: capture.setStreamFps,
          ),
        ),
      ],
    ];
  }

  /// The Corrections page of the Camera tab, with a way back.
  List<Widget> _corrections() {
    final ProbeController c = controller;
    return <Widget>[
      ListTile(
        leading: const Icon(Icons.arrow_back),
        title: const Text(
          'Corrections',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        onTap: () => onCorrections(false),
      ),
      if (!c.streaming || c.measurementValues.isEmpty)
        const _Note('Waiting for the camera')
      else
        ...measurementItems(c),
    ];
  }

  List<Widget> _more(BuildContext context) {
    final ProbeController c = controller;
    final VisibleCamera camera = overlay.camera;
    return <Widget>[
      ListTile(
        title: const Text('Diagnostics'),
        subtitle: const Text(
          'Raw data, model options, manual calibration, log export',
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => DisplayTurned(
              controller: c,
              child: ProbePage(controller: c),
            ),
          ),
        ),
      ),
      if (kCameraOverlayEnabled) ...<Widget>[
        const _Sub('Camera overlay'),
        ListTile(
          title: const Text('Calibrate overlay'),
          subtitle: Text(
            camera.calibrated == null
                ? 'Not calibrated yet'
                : 'Calibrated (match '
                      '${(camera.calibrated!.score * 100).round()} %)',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => DisplayTurned(
                controller: c,
                child: OverlayCalibrationPage(controller: c, overlay: overlay),
              ),
            ),
          ),
        ),
        _Pad(
          _Seg<OverlayMode>(
            values: const <(OverlayMode, String)>[
              (OverlayMode.edges, 'Edges'),
              (OverlayMode.blend, 'Blend'),
            ],
            selected: camera.mode,
            onSelect: camera.setMode,
          ),
        ),
        _SliderRow(
          label: camera.mode == OverlayMode.edges
              ? 'Edge strength'
              : 'Camera share',
          value: '${(camera.strength * 100).round()} %',
          slider: (BuildContext context) => Slider(
            value: camera.strength,
            onChangeStart: (_) => peekStart(context),
            onChangeEnd: (_) => peekEnd(context),
            onChanged: camera.setStrength,
          ),
        ),
        SwitchListTile(
          title: const Text('Follow distance (parallax)'),
          subtitle: const Text(
            'Keeps re-aligning while you move, since the two cameras are '
            'about 10 cm apart.',
          ),
          value: camera.liveAlign,
          onChanged: camera.setLiveAlign,
        ),
        if (camera.calibrated != null)
          ListTile(
            title: const Text('Reset overlay calibration'),
            leading: const Icon(Icons.restart_alt),
            onTap: camera.resetCalibration,
          ),
      ],
      FutureBuilder<PackageInfo>(
        future: _packageInfo,
        builder: (_, AsyncSnapshot<PackageInfo> info) {
          final String? version = info.data == null
              ? null
              : '${info.data!.version} (${info.data!.buildNumber})';
          return ListTile(
            leading: const Icon(Icons.info_outline),
            title: Text(version == null ? 'About' : 'About · $version'),
            onTap: () => _showAbout(context, c, version),
          );
        },
      ),
    ];
  }
}

/// About and licenses, turned with the display like the sheet. Built here
/// instead of with AboutDialog, whose license page would not be turned.
void _showAbout(BuildContext context, ProbeController c, String? version) {
  showDialog<void>(
    context: context,
    builder: (BuildContext context) => DisplayTurned(
      controller: c,
      child: AlertDialog(
        title: const Text('thermaLab'),
        content: Text(
          '${version ?? ''}\n\nGNU General Public License v3.0',
          textAlign: TextAlign.start,
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => DisplayTurned(
                  controller: c,
                  child: LicensePage(
                    applicationName: 'thermaLab',
                    applicationVersion: version,
                    applicationLegalese: 'GNU General Public License v3.0',
                  ),
                ),
              ),
            ),
            child: const Text('Licenses'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    ),
  );
}

/// [messenger] shows the result; by default the one around [context].
Future<void> measureLensShading(
  BuildContext context,
  ProbeController c, {
  ScaffoldMessengerState? messenger,
}) async {
  final bool? go = await showDialog<bool>(
    context: context,
    builder: (BuildContext context) => DisplayTurned(
      controller: c,
      child: AlertDialog(
        title: const Text('Measure lens shading'),
        content: const Text(
          'Point the camera at a surface that has the same temperature '
          'everywhere: a plain wall, a closed door, or a sheet of paper held '
          'a few centimetres in front of the lens (blurry is fine). Keep it '
          'filling the whole picture and hold still for about three seconds.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Start'),
          ),
        ],
      ),
    ),
  );
  if (go != true || !context.mounted) return;
  // Taken now: the sheet may be closed while the camera measures.
  final ScaffoldMessengerState shown =
      messenger ?? ScaffoldMessenger.of(context);
  final String message = await c.calibrateFlatField();
  shown.showSnackBar(SnackBar(content: Text(message)));
}

/// Advanced, folded away: the smallest span of the automatic scale, with
/// a reset to the default.
class _MinimumSpan extends StatelessWidget {
  const _MinimumSpan(this.c);

  final ProbeController c;

  @override
  Widget build(BuildContext context) {
    final TemperatureUnit unit = c.temperatureUnit;
    final double spanMax = unit.spanFromCelsius(20).roundToDouble();
    const double standard = ViewSettings.defaultMinSpan;
    final String value = unit.formatSpan(c.minSpan, digits: 0);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: ExpansionTile(
        title: const Text('Advanced'),
        subtitle: Text('Minimum auto range $value'),
        children: <Widget>[
          _SliderRow(
            label: 'Minimum auto range',
            value: value,
            note:
                'The auto range never gets narrower than this, so evenly warm '
                'scenes stay calm instead of showing sensor noise.',
            slider: (BuildContext context) => Slider(
              value: unit.spanFromCelsius(c.minSpan).clamp(0, spanMax),
              min: 0,
              max: spanMax,
              divisions: spanMax.round(),
              label: value,
              onChangeStart: (_) => peekStart(context),
              onChangeEnd: (_) => peekEnd(context),
              onChanged: (double v) => c.setMinSpan(unit.spanToCelsius(v)),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(left: 8, bottom: 8),
              child: TextButton.icon(
                onPressed: (c.minSpan - standard).abs() < 0.01
                    ? null
                    : () => c.setMinSpan(standard),
                icon: const Icon(Icons.restart_alt, size: 18),
                label: Text('Reset to ${unit.formatSpan(standard, digits: 0)}'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The fixed scale's range, set in whole steps of the shown unit and
/// stored in °C.
class _FixedRange extends StatelessWidget {
  const _FixedRange(this.c);

  final ProbeController c;

  @override
  Widget build(BuildContext context) {
    final TemperatureUnit unit = c.temperatureUnit;
    final double lo = unit
        .fromCelsius(ViewSettings.fixedLimitLow)
        .roundToDouble();
    final double hi = unit
        .fromCelsius(ViewSettings.fixedLimitHigh)
        .roundToDouble();
    String whole(double celsius) =>
        '${unit.fromCelsius(celsius).toStringAsFixed(0)} ${unit.symbol}';
    return _SliderRow(
      label: 'Range',
      value:
          '${unit.fromCelsius(c.fixedMin).toStringAsFixed(0)} … '
          '${whole(c.fixedMax)}',
      slider: (BuildContext context) => RangeSlider(
        values: RangeValues(
          unit.fromCelsius(c.fixedMin).clamp(lo, hi),
          unit.fromCelsius(c.fixedMax).clamp(lo, hi),
        ),
        min: lo,
        max: hi,
        divisions: (hi - lo).round(),
        labels: RangeLabels(whole(c.fixedMin), whole(c.fixedMax)),
        onChangeStart: (_) => peekStart(context),
        onChangeEnd: (_) => peekEnd(context),
        onChanged: (RangeValues v) {
          if (v.end - v.start < 1) return;
          c.applySetting('fixedMin', unit.toCelsius(v.start.roundToDouble()));
          c.applySetting('fixedMax', unit.toCelsius(v.end.roundToDouble()));
        },
      ),
    );
  }
}

/// Label with the current value, a slider below and an optional note. The
/// slider is built with a context inside the item's [Peekable].
class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    required this.value,
    required this.slider,
    this.note,
  });

  final String label;
  final String value;
  final Widget Function(BuildContext context) slider;
  final String? note;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(label, style: const TextStyle(fontSize: 15)),
                ),
                Text(
                  value,
                  style: const TextStyle(
                    color: _gold,
                    fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          slider(context),
          if (note != null) _Note(note!),
        ],
      ),
    );
  }
}

/// A line between groups of sections.
class _Rule extends StatelessWidget {
  const _Rule();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.fromLTRB(16, 18, 16, 0),
    child: Divider(height: 1, thickness: 1, color: _controlLine),
  );
}

/// Section heading.
class _Sub extends StatelessWidget {
  const _Sub(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
      child: Text(
        title.toUpperCase(),
        style: const TextStyle(
          fontSize: 11,
          letterSpacing: 0.9,
          fontWeight: FontWeight.w600,
          color: Colors.white54,
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Text(
        text,
        style: const TextStyle(fontSize: 12.5, color: Colors.white54),
      ),
    );
  }
}

class _Pad extends StatelessWidget {
  const _Pad(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: child,
  );
}

/// Shows [children] only while [visible], fading them in and out while the
/// space below grows and shrinks, so switching an option on or off does not
/// make the rows under it jump.
class _Reveal extends StatelessWidget {
  const _Reveal({required this.visible, required this.children});

  final bool visible;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => AnimatedCrossFade(
    duration: const Duration(milliseconds: 220),
    sizeCurve: Curves.easeOutCubic,
    crossFadeState: visible
        ? CrossFadeState.showSecond
        : CrossFadeState.showFirst,
    firstChild: const SizedBox(width: double.infinity),
    secondChild: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

/// Compact segmented control: equal-width segments, gold when selected.
/// [onSelect] null disables it.
class _Seg<T> extends StatelessWidget {
  const _Seg({required this.values, required this.selected, this.onSelect});

  final List<(T, String)> values;
  final T selected;
  final ValueChanged<T>? onSelect;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onSelect == null ? 0.4 : 1,
      child: Container(
        height: 36,
        decoration: BoxDecoration(
          color: _control,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: _controlLine),
        ),
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: <Widget>[
            for (final (T v, String label) in values)
              Expanded(
                child: Material(
                  color: v == selected ? _gold : Colors.transparent,
                  child: InkWell(
                    onTap: onSelect == null ? null : () => onSelect!(v),
                    child: Center(
                      child: Text(
                        label,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 13,
                          color: v == selected ? Colors.black : Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Quarter turns as four segments: 0°, 90°, 180°, 270°.
class _Turns extends StatelessWidget {
  const _Turns({required this.value, this.onSelect});

  final int value;
  final ValueChanged<int>? onSelect;

  @override
  Widget build(BuildContext context) => _Seg<int>(
    values: const <(int, String)>[
      (0, '0°'),
      (1, '90°'),
      (2, '180°'),
      (3, '270°'),
    ],
    selected: value % 4,
    onSelect: onSelect,
  );
}

/// A bordered group: title, controls, then a short explanation. The
/// controls come first so they line up in cards side by side, whatever the
/// length of the explanations.
class _Card extends StatelessWidget {
  const _Card({
    required this.title,
    required this.note,
    required this.children,
  });

  final String title;
  final String note;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _controlLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            title,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          ...children,
          const SizedBox(height: 6),
          Text(
            note,
            style: const TextStyle(fontSize: 11.5, color: Colors.white54),
          ),
        ],
      ),
    );
  }
}

/// The palettes as cards showing their colours.
class _PaletteCards extends StatelessWidget {
  const _PaletteCards(this.c);

  final ProbeController c;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 64,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: Palette.all.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (BuildContext context, int i) {
          final Palette p = Palette.all[i];
          final bool on = c.palette == p;
          return InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => c.setPalette(p),
            child: Container(
              width: 104,
              decoration: BoxDecoration(
                color: _control,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: on ? _gold : _controlLine,
                  width: on ? 2 : 1,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: <Widget>[
                  Expanded(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: _colours(p)),
                      ),
                      child: const SizedBox.expand(),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      p.name,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 12,
                        color: on ? _gold : Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  static List<Color> _colours(Palette p) {
    Color at(int i) {
      final int v = p.rgba[i];
      return Color((v & 0xFF00FF00) | ((v & 0xFF) << 16) | ((v >> 16) & 0xFF));
    }

    return <Color>[for (int i = 0; i < 256; i += 32) at(i), at(255)];
  }
}

/// Compact toggle button with a small corner radius; gold when switched
/// on. Also used by the [ArrangeBar].
class SheetChip extends StatelessWidget {
  const SheetChip({
    super.key,
    required this.label,
    required this.on,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool on;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final Color fg = on ? Colors.black : Colors.white;
    const BorderRadius radius = BorderRadius.all(Radius.circular(8));
    return Material(
      color: on ? _gold : _control,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: on ? _gold : _controlLine),
      ),
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (icon != null) ...<Widget>[
                Icon(icon, size: 16, color: fg),
                const SizedBox(width: 6),
              ],
              Text(label, style: TextStyle(fontSize: 13, color: fg)),
            ],
          ),
        ),
      ),
    );
  }
}
