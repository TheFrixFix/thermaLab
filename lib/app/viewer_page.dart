import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../capture/capture_service.dart';
import '../capture/csv_logger.dart';
import '../overlay/overlay_engine.dart';
import '../overlay/overlay_feature.dart';
import '../overlay/visible_camera.dart';
import '../probe/probe_controller.dart';
import '../render/geometry.dart';
import '../render/scene_layout.dart';
import '../render/scene_painter.dart';
import 'display_turned.dart';
import 'scene_builder.dart';
import 'settings_sheet.dart';
import 'sheet_tabs.dart' show measureLensShading;

/// Main screen: the thermal image with its overlays, the toolbar, and the
/// settings sheet floating over the lower part of the picture.
class ViewerPage extends StatefulWidget {
  const ViewerPage({
    super.key,
    required this.controller,
    required this.capture,
    required this.overlay,
  });

  final ProbeController controller;
  final CaptureService capture;
  final OverlayEngine overlay;

  @override
  State<ViewerPage> createState() => _ViewerPageState();
}

class _ViewerPageState extends State<ViewerPage> {
  ProbeController get c => widget.controller;
  CaptureService get capture => widget.capture;
  VisibleCamera get camera => widget.overlay.camera;

  MeasurePoint? _dragging;
  bool _overTrash = false;

  /// Release button mode: photo or video.
  bool _videoMode = false;

  /// White flash over the image when a photo is taken.
  double _flash = 0;

  /// Settings sheet: which tab is shown and how far it is open.
  SheetTab _tab = SheetTab.look;
  SheetSize _sheet = SheetSize.closed;

  /// The Corrections page of the Camera tab is open.
  bool _corrections = false;

  /// Toolbar icon turns, counted on so a change of display orientation
  /// turns them the short way (270° to 0° is a quarter turn forward).
  int _iconQuarters = 0;

  double _iconTurns() {
    final int step = (c.screenTurns - _iconQuarters) % 4;
    _iconQuarters += step == 3 ? -1 : step;
    return _iconQuarters / 4;
  }

  /// Arranging the clock and scale on the full-size picture; the layout
  /// from before, for Cancel.
  bool _arranging = false;
  SceneLayout _layoutBefore = const SceneLayout();

  void _startArranging() => setState(() {
    _layoutBefore = c.layout;
    _arranging = true;
  });

  /// Ends arranging, keeping or dropping the new positions, and brings
  /// the sheet back.
  void _endArranging({required bool keep}) {
    c.setLayout(keep ? c.layout : _layoutBefore);
    setState(() {
      _arranging = false;
      _dragElement = null;
    });
  }

  void _closeSheet() => setState(() => _sheet = SheetSize.closed);

  /// The one-time lens shading hint was considered this session.
  bool _shadingHintChecked = false;

  /// Points out once, on the first start with a camera, that lens shading
  /// correction is not set up. Never again after that, also not when the
  /// correction is switched off later.
  Future<void> _maybeShowShadingHint() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('shadingHintShown') ?? false) return;
    await prefs.setBool('shadingHintShown', true);
    if (c.flatField != null || !mounted) return;
    final bool? setUp = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => DisplayTurned(
        controller: c,
        child: AlertDialog(
          title: const Text('Lens shading not set up'),
          content: const Text(
            'Like most thermal cameras, this one reads the edges of the '
            'picture a few degrees warmer than the centre. A one-time '
            'measurement on an evenly warm surface corrects this. You can also '
            'do it later under Settings › Camera.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Later'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Set up now'),
            ),
          ],
        ),
      ),
    );
    if (setUp == true && mounted) {
      await measureLensShading(context, c, messenger: _messenger.currentState);
    }
  }

  /// Element being dragged while arranging ('clock' or 'scale').
  String? _dragElement;
  Offset _dragStartFraction = Offset.zero;
  Offset _dragStartLocal = Offset.zero;

  /// Touch distance (logical pixels) within which a point can be grabbed.
  static const double _grabRadius = 32;
  static const double _trashSize = 56;

  /// Shows messages in the area above the toolbar, turned like the sheet
  /// so they read upright with the phone sideways.
  final GlobalKey<ScaffoldMessengerState> _messenger =
      GlobalKey<ScaffoldMessengerState>();

  void _toast(String? error, String success) {
    _messenger.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(error ?? success),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _finishCsv() async {
    final File? file = await capture.csv.finish();
    if (file == null) return;
    await SharePlus.instance.share(
      ShareParams(
        files: <XFile>[XFile(file.path, mimeType: 'text/csv')],
        subject: 'Thermal temperature log',
      ),
    );
  }

  /// Second row: optional tools (CSV logging, camera overlay).
  Widget _secondaryBar() {
    final CsvLogger csv = capture.csv;
    final bool ready = c.streaming && c.image != null && !c.calibrationPending;
    final List<Widget> items = <Widget>[
      if (kCameraOverlayEnabled)
        _ChipButton(
          icon: camera.enabled ? Icons.layers : Icons.layers_outlined,
          label: camera.starting
              ? 'Overlay…'
              : (camera.calibrated == null && camera.enabled
                    ? 'Overlay (not calibrated)'
                    : 'Overlay'),
          active: camera.enabled,
          activeColor: Colors.teal,
          onPressed: () async {
            await camera.setEnabled(!camera.enabled);
            if (camera.error != null && mounted) _toast(camera.error, '');
          },
        ),
    ];
    if (csv.enabled) {
      final Duration d = csv.elapsed;
      items.add(
        _ChipButton(
          icon: csv.recording ? Icons.pause : Icons.fiber_manual_record,
          label: csv.recording
              ? 'CSV ${d.inMinutes.toString().padLeft(2, '0')}:'
                    '${(d.inSeconds % 60).toString().padLeft(2, '0')}'
              : (csv.hasData ? 'CSV paused' : 'CSV'),
          active: csv.recording,
          onPressed: ready || csv.recording ? csv.toggle : null,
        ),
      );
      if (csv.hasData) {
        items.add(
          _ChipButton(
            icon: Icons.ios_share,
            label: 'Save CSV (${csv.rows})',
            onPressed: _finishCsv,
          ),
        );
      }
    }
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        alignment: WrapAlignment.center,
        children: items,
      ),
    );
  }

  /// Takes a photo. Success is shown by a short flash over the image; only
  /// errors produce a message.
  Future<void> _photo() async {
    setState(() => _flash = 0.75);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _flash = 0);
    });
    final String? error = await capture.takePhoto();
    if (error != null && mounted) _toast(error, '');
  }

  Future<void> _toggleRecording() async {
    final String? error = capture.recording
        ? await capture.stopRecording()
        : await capture.startRecording();
    if (error != null && mounted) _toast(error, '');
  }

  Future<void> _toggleAudio() async {
    final String? error = await capture.setRecordAudio(!capture.recordAudio);
    if (error != null && mounted) _toast(error, '');
  }

  void _release() {
    if (_videoMode || capture.recording) {
      _toggleRecording();
    } else {
      _photo();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Built here, outside the builder below that runs for every camera
    // frame, so the same widget is reused and the sheet rebuilds only on
    // its own changes.
    final Widget sheet = SettingsSheet(
      controller: c,
      capture: capture,
      overlay: widget.overlay,
      tab: _tab,
      size: _sheet,
      corrections: _corrections,
      onTab: (SheetTab t) => setState(() {
        _tab = t;
        _corrections = false;
      }),
      onSize: (SheetSize v) => setState(() => _sheet = v),
      onCorrections: (bool v) => setState(() => _corrections = v),
      onArrange: _startArranging,
    );
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        c,
        capture,
        capture.csv,
        camera,
      ]),
      builder: (BuildContext context, _) => PopScope(
        // Back cancels arranging, leaves Corrections or closes the sheet
        // before leaving the app.
        canPop: !_arranging && _sheet == SheetSize.closed,
        onPopInvokedWithResult: (bool didPop, _) {
          if (didPop) return;
          if (_arranging) {
            _endArranging(keep: false);
          } else if (_corrections) {
            setState(() => _corrections = false);
          } else {
            _closeSheet();
          }
        },
        child: Scaffold(
          backgroundColor: Colors.black,
          body: SafeArea(
            child: Column(
              children: <Widget>[
                if (!_arranging) _topBar(),
                // The sheet floats over the picture, so opening it moves
                // nothing; arranging hides everything else, so the picture
                // gets the whole screen.
                Expanded(
                  // Clips the closed sheet, which slides down out of sight.
                  child: ClipRect(
                    child: Stack(
                      children: <Widget>[
                        Positioned.fill(child: Center(child: _sceneArea())),
                        // Turned like the overlays, so they read upright
                        // with the phone sideways: the sheet, with its own
                        // overlay for slider bubbles and tooltips, and the
                        // messages, which pass touches through.
                        Positioned.fill(
                          child: RotatedBox(
                            quarterTurns: c.screenTurns,
                            child: ScaffoldMessenger(
                              key: _messenger,
                              child: Stack(
                                children: <Widget>[
                                  Positioned.fill(
                                    child: Overlay.wrap(
                                      child: _arranging
                                          ? const SizedBox.shrink()
                                          : sheet,
                                    ),
                                  ),
                                  const Positioned.fill(
                                    child: IgnorePointer(
                                      child: Scaffold(
                                        backgroundColor: Colors.transparent,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_arranging)
                  ArrangeBar(
                    controller: c,
                    onCancel: () => _endArranging(keep: false),
                    onDone: () => _endArranging(keep: true),
                  )
                else ...<Widget>[
                  // Grows and shrinks instead of jumping, since the picture
                  // and the open sheet above move with it.
                  AnimatedSize(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    child: _secondaryBar(),
                  ),
                  _toolbar(),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _topBar() {
    return SizedBox(
      height: 40,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: <Widget>[
          if (capture.streaming)
            _Badge(
              color: Colors.teal,
              text: capture.liveServer.hasViewers
                  ? 'LIVE · ${capture.liveServer.viewerCount}'
                  : 'LIVE',
            ),
          if (c.busy && c.streaming)
            const _Badge(color: Colors.blueGrey, text: 'Shutter…'),
          const SizedBox(width: 4),
        ],
      ),
    );
  }

  Widget _sceneArea() {
    if (c.streaming && (c.image == null || c.calibrationPending)) {
      return const _Calibrating();
    }
    if (!_shadingHintChecked && c.streaming && c.image != null) {
      _shadingHintChecked = true;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _maybeShowShadingHint(),
      );
    }
    if (!c.streaming || c.image == null) {
      return _NoCamera(
        status: c.status,
        busy: c.busy,
        onRetry: c.busy ? null : c.autoConnect,
      );
    }
    final SceneData? data = buildScene(
      c,
      camera: camera,
      highlightedPointId: _dragging?.id,
      editing: _arranging,
    );
    if (data == null) return const CircularProgressIndicator();

    final Widget scene = AspectRatio(
      aspectRatio: data.aspectRatio,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints box) {
          final Size size = box.biggest;
          final Rect trash = Rect.fromCenter(
            center: Offset(size.width / 2, size.height - _trashSize),
            width: _trashSize,
            height: _trashSize,
          );

          (int, int) toSensor(Offset local) {
            final (double u, double v) = displayToSensor(
              (local.dx / size.width).clamp(0.0, 1.0),
              (local.dy / size.height).clamp(0.0, 1.0),
              data.quarterTurns,
              mirror: data.mirror,
            );
            return (
              (u * data.sensorWidth).floor().clamp(0, data.sensorWidth - 1),
              (v * data.sensorHeight).floor().clamp(0, data.sensorHeight - 1),
            );
          }

          MeasurePoint? pointNear(Offset local) {
            MeasurePoint? best;
            double bestDist = _grabRadius;
            for (final MeasurePoint p in c.measurePoints) {
              final double d =
                  (markerOffset(size, data, p.x, p.y) - local).distance;
              if (d < bestDist) {
                best = p;
                bestDist = d;
              }
            }
            return best;
          }

          void moveTo(Offset local) {
            final MeasurePoint? p = _dragging;
            if (p == null) return;
            final (int x, int y) = toSensor(local);
            c.moveMeasurePoint(p, x, y);
            final bool over = trash.inflate(8).contains(local);
            if (over != _overTrash) setState(() => _overTrash = over);
          }

          void endDrag() {
            final MeasurePoint? p = _dragging;
            if (p != null && _overTrash) c.removeMeasurePoint(p);
            setState(() {
              _dragging = null;
              _overTrash = false;
            });
          }

          if (_arranging) {
            return GestureDetector(
              onPanStart: (DragStartDetails d) {
                final Offset at = d.localPosition;
                String? hit;
                if (data.layout.showClock &&
                    clockRect(size, data).inflate(14).contains(at)) {
                  hit = 'clock';
                } else if (data.layout.showScale &&
                    scaleRect(size, data).inflate(14).contains(at)) {
                  hit = 'scale';
                }
                if (hit == null) return;
                _dragElement = hit;
                _dragStartLocal = at;
                _dragStartFraction = hit == 'clock'
                    ? c.layout.clockPos
                    : c.layout.scalePos;
              },
              onPanUpdate: (DragUpdateDetails d) {
                final String? el = _dragElement;
                if (el == null) return;
                // Free space the fraction is relative to (element size and
                // edge margin as used by the painter).
                final Rect r = el == 'clock'
                    ? clockRect(size, data)
                    : scaleRect(size, data);
                final double margin = el == 'clock'
                    ? 0
                    : 6 * size.shortestSide / 360;
                final double freeW = size.width - 2 * margin - r.width;
                final double freeH = size.height - 2 * margin - r.height;
                final Offset delta = d.localPosition - _dragStartLocal;
                final Offset pos = Offset(
                  snapFraction(
                    _dragStartFraction.dx + (freeW > 0 ? delta.dx / freeW : 0),
                  ),
                  snapFraction(
                    _dragStartFraction.dy + (freeH > 0 ? delta.dy / freeH : 0),
                  ),
                );
                c.setLayout(
                  el == 'clock'
                      ? c.layout.copyWith(clockPos: pos)
                      : c.layout.copyWith(scalePos: pos),
                  persist: false,
                );
              },
              onPanEnd: (_) => _dragElement = null,
              child: CustomPaint(size: size, painter: ScenePainter(data)),
            );
          }

          return GestureDetector(
            // Tapping the picture closes the sheet.
            onTap: _sheet == SheetSize.closed ? null : _closeSheet,
            onLongPressStart: (LongPressStartDetails d) {
              MeasurePoint? p = pointNear(d.localPosition);
              if (p == null) {
                final (int x, int y) = toSensor(d.localPosition);
                p = c.addMeasurePoint(x, y);
                if (p == null) {
                  _toast(
                    'At most ${ProbeController.maxMeasurePoints} '
                        'points',
                    '',
                  );
                  return;
                }
              }
              setState(() => _dragging = p);
            },
            onLongPressMoveUpdate: (LongPressMoveUpdateDetails d) =>
                moveTo(d.localPosition),
            onLongPressEnd: (_) => endDrag(),
            onPanStart: (DragStartDetails d) {
              final MeasurePoint? p = pointNear(d.localPosition);
              if (p != null) setState(() => _dragging = p);
            },
            onPanUpdate: (DragUpdateDetails d) => moveTo(d.localPosition),
            onPanEnd: (_) => endDrag(),
            child: Stack(
              children: <Widget>[
                Positioned.fill(
                  child: CustomPaint(painter: ScenePainter(data)),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: AnimatedOpacity(
                      opacity: _flash,
                      duration: _flash > 0
                          ? Duration.zero
                          : const Duration(milliseconds: 280),
                      curve: Curves.easeOut,
                      child: const ColoredBox(color: Colors.white),
                    ),
                  ),
                ),
                if (_dragging != null)
                  Positioned.fromRect(
                    rect: trash,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 120),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _overTrash
                            ? Colors.red.withValues(alpha: 0.85)
                            : Colors.black54,
                        border: Border.all(color: Colors.white70),
                      ),
                      child: const Icon(
                        Icons.delete_outline,
                        color: Colors.white,
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
    // The scene is drawn in the reading orientation, the picture already
    // turned back by the display orientation; turning it all by the display
    // orientation puts the picture where the image rotation says and turns
    // only the clock, scale and labels. Upside down Android has turned the
    // app already, so only the rest is turned here. RotatedBox maps touches
    // back, so dragging works in any orientation.
    return RotatedBox(quarterTurns: c.screenTurns, child: scene);
  }

  Widget _toolbar() {
    final bool ready = c.streaming && c.image != null && !c.calibrationPending;
    final bool recording = capture.recording;
    final Duration d = capture.recordingDuration;
    const Color gold = Color(0xFFD4A84B);
    // Icons turn with the display orientation, like the clock and scale.
    final double iconTurns = _iconTurns();
    final bool sheetOpen = _sheet != SheetSize.closed;

    Widget modeLabel(String text, bool video) {
      final bool selected = _videoMode == video;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _videoMode = video),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Text(
            text,
            style: TextStyle(
              color: selected ? gold : Colors.white70,
              fontSize: 13,
              fontWeight: FontWeight.w600,
              letterSpacing: 1.6,
            ),
          ),
        ),
      );
    }

    final bool sideways = c.screenTurns.isOdd;
    final Widget time = Text(
      '● ${d.inMinutes.toString().padLeft(2, '0')}:'
      '${(d.inSeconds % 60).toString().padLeft(2, '0')}',
      style: const TextStyle(
        color: Colors.redAccent,
        fontSize: 15,
        fontWeight: FontWeight.w600,
        fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
      ),
    );
    final Widget mic = Icon(
      capture.recordingAudio ? Icons.mic : Icons.mic_off,
      size: 16,
      color: capture.recordingAudio ? Colors.redAccent : Colors.white38,
      semanticLabel: capture.recordingAudio ? 'Recording sound' : 'No sound',
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          // Sideways the recording time turns like the icons, with the
          // microphone under it. The strip makes room for it as soon as
          // video is chosen, so the picture does not move on record.
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: SizedBox(
              height: sideways && (_videoMode || recording) ? 72 : 32,
              child: Stack(
                alignment: Alignment.center,
                children: <Widget>[
                  if (recording && sideways)
                    SizedBox.square(
                      dimension: 72,
                      child: AnimatedRotation(
                        turns: iconTurns,
                        duration: const Duration(milliseconds: 250),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              time,
                              const SizedBox(height: 4),
                              mic,
                            ],
                          ),
                        ),
                      ),
                    )
                  else if (recording)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[time, const SizedBox(width: 8), mic],
                    )
                  else
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        modeLabel('PHOTO', false),
                        modeLabel('VIDEO', true),
                      ],
                    ),
                  // Sound on/off, only in video mode; the microphone
                  // permission is asked for when it is first switched on.
                  if (_videoMode && !recording)
                    Align(
                      alignment: Alignment.centerRight,
                      child: IconButton(
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        iconSize: 22,
                        tooltip: capture.recordAudio
                            ? 'Sound on: tap to record without sound'
                            : 'Sound off: tap to record sound',
                        onPressed: _toggleAudio,
                        icon: AnimatedRotation(
                          turns: iconTurns,
                          duration: const Duration(milliseconds: 250),
                          child: Icon(
                            capture.recordAudio ? Icons.mic : Icons.mic_off,
                            color: capture.recordAudio ? gold : Colors.white54,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: <Widget>[
              _ToolButton(
                icon: Icons.shutter_speed,
                label: 'Shutter',
                turns: iconTurns,
                onPressed: ready && !c.busy && c.canTriggerShutter
                    ? c.runShutterCorrection
                    : null,
              ),
              _ReleaseButton(
                mode: recording
                    ? _ReleaseMode.recording
                    : (_videoMode ? _ReleaseMode.video : _ReleaseMode.photo),
                onPressed: ready || recording ? _release : null,
              ),
              _ToolButton(
                icon: Icons.settings,
                label: 'Settings',
                turns: iconTurns,
                active: sheetOpen,
                onPressed: () => setState(
                  () =>
                      _sheet = sheetOpen ? SheetSize.closed : SheetSize.normal,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

enum _ReleaseMode { photo, video, recording }

/// The big round release button, styled after phone camera apps: white for
/// photos, red dot for video, red square to stop a recording.
class _ReleaseButton extends StatefulWidget {
  const _ReleaseButton({required this.mode, required this.onPressed});

  final _ReleaseMode mode;
  final VoidCallback? onPressed;

  @override
  State<_ReleaseButton> createState() => _ReleaseButtonState();
}

class _ReleaseButtonState extends State<_ReleaseButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    const Color gold = Color(0xFFD4A84B);
    const Color red = Color(0xFFD9342B);
    final bool enabled = widget.onPressed != null;
    final _ReleaseMode mode = widget.mode;
    final Color ring = mode == _ReleaseMode.photo ? Colors.white : gold;
    final Widget inner = switch (mode) {
      _ReleaseMode.photo => Container(
        key: const ValueKey<String>('photo'),
        width: 58,
        height: 58,
        decoration: const BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
        ),
      ),
      _ReleaseMode.video => Container(
        key: const ValueKey<String>('video'),
        width: 54,
        height: 54,
        decoration: const BoxDecoration(color: red, shape: BoxShape.circle),
      ),
      _ReleaseMode.recording => Container(
        key: const ValueKey<String>('stop'),
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: red,
          borderRadius: BorderRadius.circular(5),
        ),
      ),
    };

    return Semantics(
      button: true,
      label: switch (mode) {
        _ReleaseMode.photo => 'Take photo',
        _ReleaseMode.video => 'Start video',
        _ReleaseMode.recording => 'Stop video',
      },
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _down = true) : null,
        onTapUp: enabled ? (_) => setState(() => _down = false) : null,
        onTapCancel: () => setState(() => _down = false),
        onTap: widget.onPressed,
        child: AnimatedOpacity(
          opacity: enabled ? 1 : 0.35,
          duration: const Duration(milliseconds: 150),
          child: AnimatedScale(
            scale: _down ? 0.88 : 1,
            duration: const Duration(milliseconds: 90),
            child: Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: ring, width: 3),
              ),
              alignment: Alignment.center,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 160),
                transitionBuilder: (Widget child, Animation<double> a) =>
                    ScaleTransition(scale: a, child: child),
                child: inner,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.turns = 0,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  /// Turns of the icon, following the display orientation.
  final double turns;

  /// Gold while what the button opens is open.
  final bool active;

  @override
  Widget build(BuildContext context) {
    final bool enabled = onPressed != null;
    final Color fg = !enabled
        ? Colors.white24
        : (active ? const Color(0xFFD4A84B) : Colors.white);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onPressed,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        // Icon and label turn together, so the label stays readable. The
        // square box keeps them inside the toolbar in every orientation.
        child: SizedBox.square(
          dimension: 56,
          child: AnimatedRotation(
            turns: turns,
            duration: const Duration(milliseconds: 250),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(icon, color: fg, size: 30),
                  const SizedBox(height: 2),
                  Text(label, style: TextStyle(color: fg, fontSize: 12)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.color, required this.text});

  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Shown from connecting until the first shutter correction is done, so the
/// raw, striped sensor image never appears.
class _Calibrating extends StatelessWidget {
  const _Calibrating();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox.square(
            dimension: 48,
            child: CircularProgressIndicator(strokeWidth: 3),
          ),
          SizedBox(height: 16),
          Text(
            'Calibrating camera…',
            style: TextStyle(color: Colors.white70, fontSize: 16),
          ),
          SizedBox(height: 4),
          Text(
            'This takes a few seconds',
            style: TextStyle(color: Colors.white38, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

class _NoCamera extends StatelessWidget {
  const _NoCamera({required this.status, required this.busy, this.onRetry});

  final String status;
  final bool busy;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Icon(Icons.usb, color: Colors.white38, size: 48),
          const SizedBox(height: 12),
          Text(
            busy ? status : 'Plug in the camera',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, fontSize: 16),
          ),
          const SizedBox(height: 12),
          if (busy)
            const CircularProgressIndicator()
          else
            OutlinedButton(onPressed: onRetry, child: const Text('Connect')),
        ],
      ),
    );
  }
}

class _ChipButton extends StatelessWidget {
  const _ChipButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.active = false,
    this.activeColor = Colors.redAccent,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool active;
  final Color activeColor;

  @override
  Widget build(BuildContext context) {
    final bool enabled = onPressed != null;
    final Color fg = enabled ? Colors.white : Colors.white30;
    return Material(
      color: active ? activeColor.withValues(alpha: 0.85) : Colors.white10,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, size: 18, color: fg),
              const SizedBox(width: 6),
              Text(label, style: TextStyle(color: fg, fontSize: 13)),
            ],
          ),
        ),
      ),
    );
  }
}
