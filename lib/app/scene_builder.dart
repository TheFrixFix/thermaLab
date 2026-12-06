import 'dart:ui' as ui;

import '../overlay/visible_camera.dart';
import '../probe/probe_controller.dart';
import '../render/scene_layout.dart';
import '../render/scene_painter.dart';

/// Assembles the drawable scene from the controller's latest frame, or null
/// while there is nothing to show. With [still] the scale shows the range
/// the picture is coloured with instead of its printed ends: a photo is a
/// single frame, so its scale must match that frame's colours exactly.
SceneData? buildScene(
  ProbeController c, {
  VisibleCamera? camera,
  int? highlightedPointId,
  bool editing = false,
  bool still = false,
}) {
  final ui.Image? image = c.image;
  final FrameStats? s = c.stats;
  final f = c.frame;
  if (image == null || s == null || f == null || c.calibrationPending) {
    return null;
  }

  final (double, double) cold =
      c.coldMarker ?? (s.coldest.$1.toDouble(), s.coldest.$2.toDouble());
  final (double, double) hot =
      c.hotMarker ?? (s.hottest.$1.toDouble(), s.hottest.$2.toDouble());
  final SceneLayout layout = c.layout;
  final List<SceneMarker> markers = <SceneMarker>[
    if (layout.showColdest)
      SceneMarker(
        x: cold.$1,
        y: cold.$2,
        temperature: c.printedMin,
        kind: MarkerKind.coldest,
      ),
    if (layout.showHottest)
      SceneMarker(
        x: hot.$1,
        y: hot.$2,
        temperature: c.printedMax,
        kind: MarkerKind.hottest,
      ),
    if (layout.showCentre)
      SceneMarker(
        x: (f.width ~/ 2).toDouble(),
        y: (f.height ~/ 2).toDouble(),
        temperature: c.printedCentre,
        kind: MarkerKind.centre,
      ),
  ];
  int? highlighted;
  for (int i = 0; i < c.measurePoints.length; i++) {
    final MeasurePoint p = c.measurePoints[i];
    if (p.id == highlightedPointId) highlighted = markers.length;
    markers.add(
      SceneMarker(
        x: p.x.toDouble(),
        y: p.y.toDouble(),
        temperature: c.pointTemperature(p),
        kind: MarkerKind.user,
        label: '${i + 1}',
      ),
    );
  }

  final (double scaleLow, double scaleHigh) = still
      ? (c.scaleLow, c.scaleHigh)
      : c.printedScale;
  return SceneData(
    image: image,
    sensorWidth: f.width,
    sensorHeight: f.height,
    // Drawn in the reading orientation; the screen turns it by viewTurns.
    quarterTurns: c.pictureTurns,
    palette: c.palette,
    scaleLow: scaleLow,
    scaleHigh: scaleHigh,
    temperatureUnit: c.temperatureUnit,
    markers: markers,
    timestamp: DateTime.now(),
    highlightedMarker: highlighted,
    layout: layout,
    editing: editing,
    labelOutline: c.labelOutline,
    scaleStyle: c.scaleStyle,
    scaleUnit: c.scaleUnit,
    mirror: c.mirror,
    overlay: _overlayLayer(camera),
  );
}

OverlayLayer? _overlayLayer(VisibleCamera? camera) {
  if (camera == null || !camera.enabled) return null;
  final bool blend = camera.mode == OverlayMode.blend;
  final ui.Image? img = blend ? camera.grey : camera.edges;
  if (img == null) return null;
  return OverlayLayer(
    image: img,
    centerX: camera.current.centerX,
    centerY: camera.current.centerY,
    width: camera.current.width,
    mirrored: camera.current.mirrored,
    blend: blend,
    strength: camera.strength,
  );
}
