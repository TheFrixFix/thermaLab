import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../capture/capture_service.dart';
import '../overlay/overlay_engine.dart';
import '../probe/probe_controller.dart';
import '../render/scene_layout.dart';
import 'sheet_tabs.dart';

const Color _gold = Color(0xFFD4A84B);
const Color _panel = Color(0xF21B1B1E);
const Color _line = Color(0xFF333338);

/// The sections of the settings sheet.
enum SheetTab {
  look('Look', Icons.palette_outlined),
  scale('Scale', Icons.thermostat),
  camera('Camera', Icons.photo_camera_outlined),
  record('Record', Icons.show_chart),
  live('Live', Icons.wifi_tethering),
  more('More', Icons.more_horiz);

  const SheetTab(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// How far the settings sheet is open.
enum SheetSize { closed, normal, tall }

/// Every setting in one tabbed sheet. It floats over the lower part of the
/// picture and stops above the toolbar, so the picture keeps its place and
/// size while settings change, and the release button, PHOTO / VIDEO and
/// the mic stay usable.
///
/// The viewer owns the tab, the size and whether the Corrections page is
/// open, so tapping the picture, Settings or Back can change them. The sheet
/// rebuilds only when settings change, not for every camera frame, and
/// builds no content at all while closed.
class SettingsSheet extends StatefulWidget {
  const SettingsSheet({
    super.key,
    required this.controller,
    required this.capture,
    required this.overlay,
    required this.tab,
    required this.size,
    required this.corrections,
    required this.onTab,
    required this.onSize,
    required this.onCorrections,
    required this.onArrange,
  });

  final ProbeController controller;
  final CaptureService capture;
  final OverlayEngine overlay;
  final SheetTab tab;
  final SheetSize size;

  /// The Corrections page of the Camera tab is shown.
  final bool corrections;
  final ValueChanged<SheetTab> onTab;
  final ValueChanged<SheetSize> onSize;
  final ValueChanged<bool> onCorrections;

  /// Starts arranging the clock and scale on the full-size picture.
  final VoidCallback onArrange;

  @override
  State<SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<SettingsSheet> {
  /// The item whose slider is being dragged, see [Peekable].
  final ValueNotifier<Object?> _peek = ValueNotifier<Object?>(null);

  /// Height while the sheet follows a finger on its header, and while it
  /// slides away after being dragged closed; null otherwise.
  double? _dragHeight;

  /// Content is built while open and during the closing slide only.
  bool _built = false;

  @override
  void initState() {
    super.initState();
    _built = widget.size != SheetSize.closed;
  }

  @override
  void didUpdateWidget(SettingsSheet old) {
    super.didUpdateWidget(old);
    if (widget.size != SheetSize.closed) {
      _built = true;
      if (old.size == SheetSize.closed) _dragHeight = null;
    }
    // A slider removed mid-drag never ends its peek.
    if (widget.tab != old.tab ||
        widget.size != old.size ||
        widget.corrections != old.corrections) {
      _peek.value = null;
    }
  }

  @override
  void dispose() {
    _peek.dispose();
    super.dispose();
  }

  /// Snaps to the nearest size when the finger lifts, or follows a fling.
  void _dragEnd(double velocity, double normal, double tall) {
    final double h = _dragHeight ?? normal;
    SheetSize target;
    if (velocity < -500) {
      target = h < normal ? SheetSize.normal : SheetSize.tall;
    } else if (velocity > 500) {
      target = h > normal ? SheetSize.normal : SheetSize.closed;
    } else {
      final List<(SheetSize, double)> stops = <(SheetSize, double)>[
        (SheetSize.closed, 0),
        (SheetSize.normal, normal),
        (SheetSize.tall, tall),
      ];
      target = stops
          .reduce((a, b) => (a.$2 - h).abs() <= (b.$2 - h).abs() ? a : b)
          .$1;
    }
    setState(() {
      // Dragged closed: slide away from where the finger left it.
      if (target != SheetSize.closed) _dragHeight = null;
    });
    widget.onSize(target);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) {
        // Turned sideways (wider than the screen) the sheet has only the
        // phone's width to grow in, so it keeps some of that for the picture.
        final bool turned = box.maxWidth > MediaQuery.sizeOf(context).width;
        final double normal = math.min(
          MediaQuery.sizeOf(context).height * 0.4,
          box.maxHeight * (turned ? 0.6 : 1),
        );
        final double tall = math.max(normal, box.maxHeight - 48);
        final bool open = widget.size != SheetSize.closed;
        final bool dragging = _dragHeight != null && open;
        final double height =
            _dragHeight ?? (widget.size == SheetSize.tall ? tall : normal);
        return Align(
          alignment: Alignment.bottomCenter,
          child: IgnorePointer(
            ignoring: !open,
            child: AnimatedSlide(
              offset: open ? Offset.zero : const Offset(0, 1.05),
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              onEnd: () {
                if (widget.size == SheetSize.closed) {
                  setState(() {
                    _built = false;
                    _dragHeight = null;
                  });
                }
              },
              child: AnimatedContainer(
                duration: dragging
                    ? Duration.zero
                    : const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                height: height,
                child: !_built
                    ? null
                    : _PeekScope(
                        notifier: _peek,
                        child: ValueListenableBuilder<Object?>(
                          valueListenable: _peek,
                          builder: (BuildContext context, Object? p, _) =>
                              _frame(p != null, normal, tall),
                        ),
                      ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _frame(bool peeking, double normal, double tall) {
    // Handle and tab row both resize the sheet; it follows the finger.
    final Widget header = GestureDetector(
      behavior: HitTestBehavior.translucent,
      onVerticalDragStart: (_) => setState(
        () => _dragHeight = widget.size == SheetSize.tall ? tall : normal,
      ),
      onVerticalDragUpdate: (DragUpdateDetails d) => setState(
        () =>
            _dragHeight = ((_dragHeight ?? normal) - d.delta.dy).clamp(0, tall),
      ),
      onVerticalDragEnd: (DragEndDetails d) =>
          _dragEnd(d.primaryVelocity ?? 0, normal, tall),
      onVerticalDragCancel: () => setState(() => _dragHeight = null),
      child: Column(
        children: <Widget>[
          Stack(
            children: <Widget>[
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => widget.onSize(
                  widget.size == SheetSize.tall
                      ? SheetSize.normal
                      : SheetSize.tall,
                ),
                child: SizedBox(
                  height: 26,
                  child: Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white38,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 4,
                top: 0,
                child: IconButton(
                  tooltip: 'Close',
                  visualDensity: VisualDensity.compact,
                  iconSize: 20,
                  color: Colors.white54,
                  onPressed: () => widget.onSize(SheetSize.closed),
                  icon: const Icon(Icons.close),
                ),
              ),
            ],
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: _line)),
            ),
            child: Row(
              children: <Widget>[
                for (final SheetTab t in SheetTab.values)
                  Expanded(child: _tabButton(t)),
              ],
            ),
          ),
        ],
      ),
    );

    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      decoration: BoxDecoration(
        color: peeking ? Colors.transparent : _panel,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
        border: Border(
          top: BorderSide(color: peeking ? Colors.transparent : _line),
        ),
      ),
      // Clips the content while the sheet is dragged very low.
      clipBehavior: Clip.hardEdge,
      child: Column(
        children: <Widget>[
          // Faded out while peeking, and not touchable then either.
          IgnorePointer(
            ignoring: peeking,
            child: AnimatedOpacity(
              opacity: peeking ? 0 : 1,
              duration: const Duration(milliseconds: 150),
              child: header,
            ),
          ),
          Expanded(
            child: SheetTabContent(
              key: ValueKey<(SheetTab, bool)>((widget.tab, widget.corrections)),
              tab: widget.tab,
              corrections: widget.corrections,
              controller: widget.controller,
              capture: widget.capture,
              overlay: widget.overlay,
              onCorrections: widget.onCorrections,
              onArrange: widget.onArrange,
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabButton(SheetTab t) {
    final bool on = t == widget.tab;
    final Color fg = on ? _gold : Colors.white60;
    return InkWell(
      onTap: () => widget.onTab(t),
      child: Container(
        padding: const EdgeInsets.fromLTRB(0, 4, 0, 7),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: on ? _gold : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(t.icon, size: 20, color: fg),
            const SizedBox(height: 2),
            Text(
              t.label,
              maxLines: 1,
              style: TextStyle(fontSize: 12, color: fg),
            ),
          ],
        ),
      ),
    );
  }
}

/// While a slider in the sheet is dragged, the sheet turns transparent and
/// every item but the one being dragged fades out, so the change shows on
/// the whole picture. Each top-level item of a tab is a [Peekable]; its
/// sliders call [peekStart] and [peekEnd].
class _PeekScope extends InheritedNotifier<ValueNotifier<Object?>> {
  const _PeekScope({required super.notifier, required super.child});
}

class _PeekItem extends InheritedWidget {
  const _PeekItem({required this.token, required super.child});

  final Object token;

  @override
  bool updateShouldNotify(_PeekItem old) => false;
}

/// One item of a sheet tab that stays visible while its own slider is
/// dragged and fades out, untouchable, while another one is.
class Peekable extends StatefulWidget {
  const Peekable({super.key, required this.child});

  final Widget child;

  @override
  State<Peekable> createState() => _PeekableState();
}

class _PeekableState extends State<Peekable> {
  final Object _token = Object();
  ValueNotifier<Object?>? _scope;

  @override
  void dispose() {
    // Removed while its slider was dragged: end the peek.
    if (identical(_scope?.value, _token)) _scope?.value = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _scope = context.dependOnInheritedWidgetOfExactType<_PeekScope>()?.notifier;
    final Object? active = _scope?.value;
    final bool shown = active == null || identical(active, _token);
    return _PeekItem(
      token: _token,
      child: IgnorePointer(
        ignoring: !shown,
        child: AnimatedOpacity(
          opacity: shown ? 1 : 0,
          duration: const Duration(milliseconds: 150),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            margin: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: active != null && shown
                  ? const Color(0xD9000000)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// Call from a slider's `onChangeStart` inside a [Peekable].
void peekStart(BuildContext context) {
  final _PeekItem? item = context.getInheritedWidgetOfExactType<_PeekItem>();
  final ValueNotifier<Object?>? scope = context
      .getInheritedWidgetOfExactType<_PeekScope>()
      ?.notifier;
  if (item != null && scope != null) scope.value = item.token;
}

/// Call from a slider's `onChangeEnd`.
void peekEnd(BuildContext context) {
  context.getInheritedWidgetOfExactType<_PeekScope>()?.notifier?.value = null;
}

/// Bottom bar while the clock and scale are arranged. Sheet, toolbar and
/// top bar are hidden then, so the picture gets the whole screen; the clock
/// and scale are dragged on it.
class ArrangeBar extends StatelessWidget {
  const ArrangeBar({
    super.key,
    required this.controller,
    required this.onCancel,
    required this.onDone,
  });

  final ProbeController controller;
  final VoidCallback onCancel;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final ProbeController c = controller;
    final SceneLayout l = c.layout;
    void layout(SceneLayout v) => c.setLayout(v, persist: false);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Text(
            'Drag the clock and scale to move them.',
            style: TextStyle(fontSize: 12, color: Colors.white54),
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              SheetChip(
                icon: Icons.schedule,
                label: 'Clock',
                on: l.showClock,
                onTap: () => layout(l.copyWith(showClock: !l.showClock)),
              ),
              const SizedBox(width: 6),
              SheetChip(
                icon: Icons.thermostat,
                label: 'Scale',
                on: l.showScale,
                onTap: () => layout(l.copyWith(showScale: !l.showScale)),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => layout(
                  l.copyWith(
                    clockPos: const SceneLayout().clockPos,
                    scalePos: const SceneLayout().scalePos,
                  ),
                ),
                child: const Text('Reset'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton(
                  onPressed: onCancel,
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _gold,
                    foregroundColor: Colors.black,
                  ),
                  onPressed: onDone,
                  child: const Text('Done'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
