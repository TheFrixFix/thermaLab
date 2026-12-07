import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../probe/probe_controller.dart';
import '../render/geometry.dart' as geometry;

/// Feeds the phone's tilt to the display orientation while it is set to
/// follow the phone. The app is locked to portrait, so the tilt comes from
/// the orientation sensor (channel `t2s_thermal/orientation` in
/// `MainActivity.kt`), read only while automatic orientation is on and the
/// app is in front.
class AutoOrientation {
  AutoOrientation(this.controller) {
    controller.stateTick.addListener(_update);
    _lifecycle = AppLifecycleListener(onStateChange: (_) => _update());
    _update();
  }

  final ProbeController controller;

  static const EventChannel _channel = EventChannel('t2s_thermal/orientation');

  late final AppLifecycleListener _lifecycle;
  StreamSubscription<dynamic>? _tilt;

  void _update() {
    final AppLifecycleState? state = WidgetsBinding.instance.lifecycleState;
    final bool want =
        controller.autoViewTurns &&
        (state == null || state == AppLifecycleState.resumed);
    if (want && _tilt == null) {
      _tilt = _channel.receiveBroadcastStream().listen((dynamic degrees) {
        if (degrees is! int) return;
        controller.setSensedViewTurns(
          geometry.displayTurnsForTilt(degrees, controller.viewTurns),
        );
      }, onError: (Object _) {});
    } else if (!want && _tilt != null) {
      _tilt!.cancel();
      _tilt = null;
    }
  }

  void dispose() {
    controller.stateTick.removeListener(_update);
    _lifecycle.dispose();
    _tilt?.cancel();
  }
}
