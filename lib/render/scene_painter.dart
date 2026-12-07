import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../t2s/temperature_unit.dart';
import 'geometry.dart';
import 'palette.dart';
import 'scene_layout.dart';

/// The phone camera picture laid over or under the thermal image.
class OverlayLayer {
  const OverlayLayer({
    required this.image,
    required this.centerX,
    required this.centerY,
    required this.width,
    required this.mirrored,
    required this.blend,
    required this.strength,
  });

  /// Grey picture (blend) or white edges with alpha (edge mode).
  final ui.Image image;

  /// Where the thermal image lies in [image], as fractions of its size.
  final double centerX;
  final double centerY;
  final double width;

  /// The camera crop must be flipped to match the thermal image.
  final bool mirrored;

  /// Blend mode (grey picture under a translucent thermal image) instead
  /// of edges drawn over it.
  final bool blend;

  /// 0..1: edge opacity, or camera share in blend mode.
  final double strength;
}

/// A labelled spot drawn on the thermal image.
class SceneMarker {
  const SceneMarker({
    required this.x,
    required this.y,
    required this.temperature,
    required this.kind,
    this.label,
  });

  /// Sensor pixel coordinates (fractional while a marker glides).
  final double x;
  final double y;
  final double? temperature;
  final MarkerKind kind;

  /// Optional short tag shown before the temperature (e.g. "1").
  final String? label;
}

enum MarkerKind { centre, hottest, coldest, user }

/// Everything needed to draw one frame of the viewer. The same data drives
/// the screen, photos, videos and the live stream, so they look identical.
class SceneData {
  const SceneData({
    required this.image,
    required this.sensorWidth,
    required this.sensorHeight,
    required this.quarterTurns,
    required this.palette,
    required this.scaleLow,
    required this.scaleHigh,
    this.temperatureUnit = TemperatureUnit.celsius,
    required this.markers,
    required this.timestamp,
    this.highlightedMarker,
    this.layout = const SceneLayout(),
    this.editing = false,
    this.labelOutline = 1,
    this.scaleStyle = ScaleStyle.detailed,
    this.scaleUnit = ScaleUnit.side,
    this.mirror = false,
    this.overlay,
  });

  final ui.Image image;
  final int sensorWidth;
  final int sensorHeight;
  final int quarterTurns;
  final Palette palette;
  final double scaleLow;
  final double scaleHigh;

  /// Unit of all shown temperatures; [scaleLow], [scaleHigh] and the
  /// marker temperatures are in °C and converted while drawing.
  final TemperatureUnit temperatureUnit;

  final List<SceneMarker> markers;
  final DateTime timestamp;

  /// Index into [markers] that is being dragged, drawn emphasised.
  final int? highlightedMarker;

  /// Visibility and position of clock, scale and markers.
  final SceneLayout layout;

  /// Layout edit mode: movable elements get an outline.
  final bool editing;

  /// Outline around marker labels: 0 shadow only, 1 normal, 2 thick.
  final int labelOutline;

  /// Look of the scale and where the simple one shows its unit.
  final ScaleStyle scaleStyle;
  final ScaleUnit scaleUnit;

  /// Thermal image flipped horizontally after rotation.
  final bool mirror;

  /// Phone camera layer, null when the overlay is off.
  final OverlayLayer? overlay;

  SceneData withImage(ui.Image other, {OverlayLayer? overlay}) => SceneData(
    image: other,
    sensorWidth: sensorWidth,
    sensorHeight: sensorHeight,
    quarterTurns: quarterTurns,
    palette: palette,
    scaleLow: scaleLow,
    scaleHigh: scaleHigh,
    temperatureUnit: temperatureUnit,
    markers: markers,
    timestamp: timestamp,
    highlightedMarker: highlightedMarker,
    layout: layout,
    editing: editing,
    labelOutline: labelOutline,
    scaleStyle: scaleStyle,
    scaleUnit: scaleUnit,
    mirror: mirror,
    overlay: overlay ?? this.overlay,
  );

  /// Aspect ratio (width / height) of the rotated image.
  double get aspectRatio => quarterTurns.isOdd
      ? sensorHeight / sensorWidth
      : sensorWidth / sensorHeight;
}

/// Draws [data] into a rectangle of [size] starting at the origin.
void paintScene(Canvas canvas, Size size, SceneData data) {
  final OverlayLayer? overlay = data.overlay;
  if (overlay != null && overlay.blend) {
    _paintOverlay(canvas, size, overlay, 1.0);
    _paintImage(canvas, size, data, opacity: 1 - 0.75 * overlay.strength);
  } else {
    _paintImage(canvas, size, data);
    if (overlay != null) _paintOverlay(canvas, size, overlay, overlay.strength);
  }
  // Text and stroke sizes follow the output size so a 480 px video frame
  // and a phone screen look alike.
  final double unit = size.shortestSide / 360.0;
  for (int i = 0; i < data.markers.length; i++) {
    _paintMarker(
      canvas,
      size,
      data,
      data.markers[i],
      unit,
      highlighted: i == data.highlightedMarker,
    );
  }
  if (data.layout.showScale) _paintScale(canvas, size, data, unit);
  if (data.layout.showClock) _paintTimestamp(canvas, size, data, unit);
  if (data.editing) {
    final Paint frame = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5 * unit
      ..color = const Color(0xFFD4A84B);
    if (data.layout.showScale) {
      _dashedRect(canvas, scaleRect(size, data).inflate(2 * unit), frame, unit);
    }
    if (data.layout.showClock) {
      _dashedRect(canvas, clockRect(size, data).inflate(1 * unit), frame, unit);
    }
  }
}

void _dashedRect(Canvas canvas, Rect r, Paint paint, double unit) {
  final double dash = 5 * unit;
  final double gap = 3.5 * unit;
  void line(Offset a, Offset b) {
    final double length = (b - a).distance;
    final Offset dir = (b - a) / length;
    for (double t = 0; t < length; t += dash + gap) {
      canvas.drawLine(a + dir * t, a + dir * math.min(t + dash, length), paint);
    }
  }

  line(r.topLeft, r.topRight);
  line(r.topRight, r.bottomRight);
  line(r.bottomRight, r.bottomLeft);
  line(r.bottomLeft, r.topLeft);
}

double _unit(Size size) => size.shortestSide / 360.0;

/// Places an element of [w] x [h] at fractional position [pos] inside the
/// image, keeping [margin] to the edges.
Rect _place(Size size, Offset pos, double w, double h, double margin) {
  final double freeW = math.max(0, size.width - 2 * margin - w);
  final double freeH = math.max(0, size.height - 2 * margin - h);
  return Rect.fromLTWH(margin + pos.dx * freeW, margin + pos.dy * freeH, w, h);
}

/// Draws the part of the camera picture that matches the thermal view.
void _paintOverlay(Canvas canvas, Size size, OverlayLayer o, double opacity) {
  final ui.Image img = o.image;
  final double w = o.width * img.width;
  final double h = w * size.height / size.width;
  final Rect src = Rect.fromCenter(
    center: Offset(o.centerX * img.width, o.centerY * img.height),
    width: w,
    height: h,
  );
  canvas.save();
  canvas.clipRect(Offset.zero & size);
  if (o.mirrored) {
    canvas.translate(size.width, 0);
    canvas.scale(-1, 1);
  }
  canvas.drawImageRect(
    img,
    src,
    Offset.zero & size,
    Paint()
      ..filterQuality = FilterQuality.medium
      ..color = Color.fromRGBO(255, 255, 255, opacity.clamp(0.0, 1.0)),
  );
  canvas.restore();
}

void _paintImage(
  Canvas canvas,
  Size size,
  SceneData data, {
  double opacity = 1,
}) {
  final ui.Image img = data.image;
  canvas.save();
  canvas.translate(size.width / 2, size.height / 2);
  if (data.mirror) canvas.scale(-1, 1);
  canvas.rotate(data.quarterTurns % 4 * math.pi / 2);
  // In the rotated frame the image spans the unrotated dimensions.
  final bool odd = data.quarterTurns.isOdd;
  final double w = odd ? size.height : size.width;
  final double h = odd ? size.width : size.height;
  canvas.drawImageRect(
    img,
    Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
    Rect.fromCenter(center: Offset.zero, width: w, height: h),
    Paint()
      ..filterQuality = FilterQuality.medium
      ..color = Color.fromRGBO(255, 255, 255, opacity.clamp(0.0, 1.0)),
  );
  canvas.restore();
}

Offset markerOffset(Size size, SceneData data, num x, num y) {
  final (double a, double b) = sensorToDisplay(
    (x + 0.5) / data.sensorWidth,
    (y + 0.5) / data.sensorHeight,
    data.quarterTurns,
    mirror: data.mirror,
  );
  return Offset(a * size.width, b * size.height);
}

const List<Shadow> _textShadow = <Shadow>[
  Shadow(blurRadius: 3, color: Colors.black),
  Shadow(blurRadius: 1, color: Colors.black),
];

TextPainter _text(
  String s,
  double fontSize,
  Color color, {
  FontWeight weight = FontWeight.w600,
}) {
  return TextPainter(
    text: TextSpan(
      text: s,
      style: TextStyle(
        color: color,
        fontSize: fontSize,
        fontWeight: weight,
        shadows: _textShadow,
        fontFeatures: const <ui.FontFeature>[ui.FontFeature.tabularFigures()],
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
}

/// Marker label for [t] in °C, shown in [unit].
String formatTemp(double? t, TemperatureUnit unit) => t == null || t.isNaN
    ? '--'
    : '${unit.fromCelsius(t).toStringAsFixed(1)}${unit.markSuffix}';

void _paintMarker(
  Canvas canvas,
  Size size,
  SceneData data,
  SceneMarker m,
  double unit, {
  required bool highlighted,
}) {
  final Offset o = markerOffset(size, data, m.x, m.y);
  final Color color = switch (m.kind) {
    MarkerKind.centre => Colors.white,
    MarkerKind.hottest => const Color(0xFFFF5252),
    MarkerKind.coldest => const Color(0xFF40C4FF),
    MarkerKind.user => const Color(0xFFFFEB3B),
  };
  final double r = (highlighted ? 11 : 7) * unit;
  final Paint outline = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3.2 * unit
    ..color = Colors.black54;
  final Paint stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.6 * unit
    ..color = color;

  // Measurement points are a numbered disc centred on the measured pixel.
  double reach = r;
  if (m.kind == MarkerKind.user) {
    final TextPainter number = TextPainter(
      text: TextSpan(
        text: m.label ?? '',
        style: TextStyle(
          color: Colors.black,
          fontSize: (highlighted ? 13 : 10.5) * unit,
          fontWeight: FontWeight.w800,
          height: 1.0,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final double radius = math.max(
      (highlighted ? 10.5 : 8) * unit,
      number.width / 2 + 3.5 * unit,
    );
    canvas.drawCircle(o, radius, Paint()..color = color);
    canvas.drawCircle(
      o,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4 * unit
        ..color = Colors.black,
    );
    number.paint(canvas, o - Offset(number.width / 2, number.height / 2));
    reach = radius;
  } else {
    void shape(Paint p) {
      switch (m.kind) {
        case MarkerKind.centre:
          canvas.drawLine(o - Offset(r, 0), o + Offset(r, 0), p);
          canvas.drawLine(o - Offset(0, r), o + Offset(0, r), p);
        case MarkerKind.hottest:
        case MarkerKind.coldest:
          final bool up = m.kind == MarkerKind.hottest;
          final Path tri = Path()
            ..moveTo(o.dx, o.dy + (up ? -r : r))
            ..lineTo(o.dx - r * 0.9, o.dy + (up ? r * 0.6 : -r * 0.6))
            ..lineTo(o.dx + r * 0.9, o.dy + (up ? r * 0.6 : -r * 0.6))
            ..close();
          canvas.drawPath(tri, p);
        case MarkerKind.user:
          break;
      }
    }

    shape(outline);
    shape(stroke);
  }

  final String text = formatTemp(m.temperature, data.temperatureUnit);
  final TextPainter tp = _text(text, 12.5 * unit, color);

  // Keep the label inside the image.
  double dx = o.dx + reach + 3 * unit;
  if (dx + tp.width > size.width - 4 * unit) {
    dx = o.dx - reach - 3 * unit - tp.width;
  }
  double dy = o.dy - tp.height / 2;
  dy = dy.clamp(2 * unit, size.height - tp.height - 2 * unit);
  final Offset textAt = Offset(dx, dy);
  if (data.labelOutline > 0) {
    _outlined(
      text,
      12.5 * unit,
      data.labelOutline == 2 ? 4.5 * unit : 2.6 * unit,
    ).paint(canvas, textAt);
  }
  tp.paint(canvas, textAt);
}

/// Black stroked copy of a label, drawn underneath it for contrast.
TextPainter _outlined(String s, double fontSize, double strokeWidth) {
  return TextPainter(
    text: TextSpan(
      text: s,
      style: TextStyle(
        fontSize: fontSize,
        fontWeight: FontWeight.w600,
        fontFeatures: const <ui.FontFeature>[ui.FontFeature.tabularFigures()],
        foreground: Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeJoin = StrokeJoin.round
          ..color = Colors.black,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
}

class _ScaleGeometry {
  _ScaleGeometry(this.plate, this.bar, this.labels, this.unitLabel);
  final Rect plate;
  final Rect bar;
  final List<TextPainter> labels;
  final TextPainter unitLabel;
}

_ScaleGeometry _scaleGeometry(Size size, SceneData data) {
  final double unit = _unit(size);
  final double barW = 9 * unit;
  final double barH = math.min(size.height * 0.42, 170 * unit);
  // Labels: top, 3 intermediate, bottom.
  const int ticks = 5;
  final TemperatureUnit tu = data.temperatureUnit;
  final double high = tu.fromCelsius(data.scaleHigh);
  final double low = tu.fromCelsius(data.scaleLow);
  final List<TextPainter> labels = <TextPainter>[
    for (int i = 0; i < ticks; i++)
      _text(
        (high - (high - low) * i / (ticks - 1)).toStringAsFixed(1),
        10.5 * unit,
        Colors.white,
        weight: FontWeight.w500,
      ),
  ];
  final double labelW = labels.map((TextPainter t) => t.width).reduce(math.max);
  final TextPainter unitLabel = _text(
    tu.symbol,
    10 * unit,
    Colors.white70,
    weight: FontWeight.w500,
  );
  final double plateW = labelW + 10 * unit + barW + 4 * unit;
  final double top = 6 * unit + unitLabel.height + 2 * unit;
  final double plateH = top + barH + 8 * unit;
  final Rect plate = _place(
    size,
    data.layout.scalePos,
    plateW,
    plateH,
    6 * unit,
  );
  final Rect bar = Rect.fromLTWH(
    plate.right - 4 * unit - barW,
    plate.top + top,
    barW,
    barH,
  );
  return _ScaleGeometry(plate, bar, labels, unitLabel);
}

/// Box of the scale for the given output size.
Rect scaleRect(Size size, SceneData data) =>
    data.scaleStyle == ScaleStyle.simple
    ? _simpleScaleGeometry(size, data).box
    : _scaleGeometry(size, data).plate;

/// Palette gradient from hot (top) to cold (bottom) filling [bar].
Paint _barPaint(Rect bar, Palette palette) {
  final List<Color> colors = <Color>[
    for (int i = 255; i >= 0; i -= 17) Color(_rgbaToArgb(palette.rgba[i])),
    Color(_rgbaToArgb(palette.rgba[0])),
  ];
  return Paint()
    ..shader = ui.Gradient.linear(
      bar.topCenter,
      bar.bottomCenter,
      colors,
      <double>[for (int i = 0; i < colors.length; i++) i / (colors.length - 1)],
    );
}

void _paintScale(Canvas canvas, Size size, SceneData data, double unit) {
  if (data.scaleStyle == ScaleStyle.simple) {
    _paintSimpleScale(canvas, size, data, unit);
    return;
  }
  final _ScaleGeometry g = _scaleGeometry(size, data);
  final Rect bar = g.bar;
  canvas.drawRRect(
    RRect.fromRectAndRadius(g.plate, Radius.circular(5 * unit)),
    Paint()..color = const Color(0x66000000),
  );
  canvas.drawRect(bar, _barPaint(bar, data.palette));
  canvas.drawRect(
    bar,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8 * unit
      ..color = Colors.white70,
  );
  final int ticks = g.labels.length;
  for (int i = 0; i < ticks; i++) {
    final double y = bar.top + bar.height * i / (ticks - 1);
    final TextPainter tp = g.labels[i];
    tp.paint(canvas, Offset(bar.left - 5 * unit - tp.width, y - tp.height / 2));
    canvas.drawLine(
      Offset(bar.left - 3 * unit, y),
      Offset(bar.left, y),
      Paint()
        ..color = Colors.white70
        ..strokeWidth = 0.8 * unit,
    );
  }
  g.unitLabel.paint(
    canvas,
    Offset(
      bar.center.dx - g.unitLabel.width / 2,
      bar.top - 2 * unit - g.unitLabel.height,
    ),
  );
}

/// A text on a dark plate with slightly rounded corners, as used by the
/// simple scale. Corners that meet the bar are square.
class _Pill {
  _Pill(
    this.text,
    this.rect,
    this.radius, {
    this.squareTopRight = false,
    this.squareBottomRight = false,
  });
  final TextPainter text;
  final Rect rect;
  final double radius;
  final bool squareTopRight;
  final bool squareBottomRight;

  void paint(Canvas canvas) {
    final Radius r = Radius.circular(radius);
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        rect,
        topLeft: r,
        bottomLeft: r,
        topRight: squareTopRight ? Radius.zero : r,
        bottomRight: squareBottomRight ? Radius.zero : r,
      ),
      Paint()..color = const Color(0xB3000000),
    );
    text.paint(canvas, rect.center - Offset(text.width / 2, text.height / 2));
  }
}

class _SimpleScaleGeometry {
  _SimpleScaleGeometry(this.box, this.bar, this.high, this.low, this.unit);
  final Rect box;
  final Rect bar;
  final _Pill high;
  final _Pill low;

  /// Unit plate, null when the unit is inside the limits or hidden.
  final _Pill? unit;
}

/// Simple scale: the bar between its upper and lower limit, each on a
/// plate, and the unit where [SceneData.scaleUnit] puts it. Everything is
/// right-aligned, so a unit beside the bar uses the room under the wider
/// limit plates and sits flush against the bar.
_SimpleScaleGeometry _simpleScaleGeometry(Size size, SceneData data) {
  final double u = _unit(size);
  final ScaleUnit where = data.scaleUnit;
  final bool inPills = where == ScaleUnit.inPills;
  final TemperatureUnit tu = data.temperatureUnit;
  final String suffix = inPills ? tu.symbol : '';
  // Limits without the unit have room to be larger.
  final double limitSize = (inPills ? 13 : 15.5) * u;
  TextPainter limit(double v) => _text(
    '${tu.fromCelsius(v).toStringAsFixed(1)}$suffix',
    limitSize,
    Colors.white,
    weight: FontWeight.w600,
  );
  final TextPainter highText = limit(data.scaleHigh);
  final TextPainter lowText = limit(data.scaleLow);
  final TextPainter? unitText = inPills || where == ScaleUnit.hidden
      ? null
      : _text(tu.symbol, 14 * u, Colors.white, weight: FontWeight.w600);

  // Same padding for limits and unit.
  final double padX = 4.8 * u;
  final double padY = 2.5 * u;
  final double gap = 3 * u;
  final double radius = 3 * u;
  final double pillW = math.max(highText.width, lowText.width) + 2 * padX;
  final double pillH = highText.height + 2 * padY;
  final Size unitPill = unitText == null
      ? Size.zero
      : Size(unitText.width + 2 * padX, unitText.height + 2 * padY);
  final double barW = 12 * u;
  final double barH = math.min(size.height * 0.44, 180 * u);

  final double w = math.max(
    pillW,
    where == ScaleUnit.side
        ? barW + unitPill.width
        : math.max(barW, unitPill.width),
  );
  final double above = where == ScaleUnit.above ? unitPill.height + gap : 0;
  final double below = where == ScaleUnit.below ? unitPill.height + gap : 0;
  // The limit plates touch the bar.
  final double h = above + pillH + barH + pillH + below;

  final Rect box = _place(size, data.layout.scalePos, w, h, 6 * u);
  final double right = box.right;
  final Rect highRect = Rect.fromLTWH(
    right - pillW,
    box.top + above,
    pillW,
    pillH,
  );
  final Rect bar = Rect.fromLTWH(right - barW, highRect.bottom, barW, barH);
  final Rect lowRect = Rect.fromLTWH(right - pillW, bar.bottom, pillW, pillH);
  _Pill? unitPillAt(double rightEdge, double centreY, {bool atBar = false}) =>
      unitText == null
      ? null
      : _Pill(
          unitText,
          Rect.fromLTWH(
            rightEdge - unitPill.width,
            centreY - unitPill.height / 2,
            unitPill.width,
            unitPill.height,
          ),
          radius,
          squareTopRight: atBar,
          squareBottomRight: atBar,
        );
  final _Pill? unitP = switch (where) {
    ScaleUnit.side => unitPillAt(bar.left, bar.center.dy, atBar: true),
    ScaleUnit.above => unitPillAt(right, box.top + unitPill.height / 2),
    ScaleUnit.below => unitPillAt(right, box.bottom - unitPill.height / 2),
    ScaleUnit.inPills || ScaleUnit.hidden => null,
  };
  return _SimpleScaleGeometry(
    box,
    bar,
    _Pill(highText, highRect, radius, squareBottomRight: true),
    _Pill(lowText, lowRect, radius, squareTopRight: true),
    unitP,
  );
}

void _paintSimpleScale(Canvas canvas, Size size, SceneData data, double unit) {
  final _SimpleScaleGeometry g = _simpleScaleGeometry(size, data);
  canvas.drawRect(g.bar, _barPaint(g.bar, data.palette));
  // The border lies inside the bar, so its outer edge lines up with the
  // plates instead of sticking out by half the stroke.
  canvas.drawRect(
    g.bar.deflate(0.5 * unit),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1 * unit
      ..color = const Color(0x80000000),
  );
  g.high.paint(canvas);
  g.low.paint(canvas);
  g.unit?.paint(canvas);
}

int _rgbaToArgb(int v) =>
    (v & 0xFF00FF00) | ((v & 0xFF) << 16) | ((v >> 16) & 0xFF);

String formatTimestamp(DateTime t) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${t.year}-${two(t.month)}-${two(t.day)} '
      '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
}

TextPainter _clockText(Size size, SceneData data) => _text(
  formatTimestamp(data.timestamp),
  11 * _unit(size),
  Colors.white,
  weight: FontWeight.w500,
);

/// Box of the timestamp; it sits flush against the image edges.
Rect clockRect(Size size, SceneData data) {
  final double unit = _unit(size);
  final TextPainter tp = _clockText(size, data);
  return _place(
    size,
    data.layout.clockPos,
    tp.width + 10 * unit,
    tp.height + 5 * unit,
    0,
  );
}

void _paintTimestamp(Canvas canvas, Size size, SceneData data, double unit) {
  final TextPainter tp = _clockText(size, data);
  final Rect plate = clockRect(size, data);
  canvas.drawRect(plate, Paint()..color = const Color(0x8C000000));
  tp.paint(canvas, plate.topLeft + Offset(5 * unit, 2.5 * unit));
}

/// Screen painter wrapper around [paintScene].
class ScenePainter extends CustomPainter {
  ScenePainter(this.data);

  final SceneData data;

  @override
  void paint(Canvas canvas, Size size) => paintScene(canvas, size, data);

  @override
  bool shouldRepaint(ScenePainter oldDelegate) => true;
}

/// Renders [data] off-screen at [size] (for photos, video and streaming).
///
/// The scene is turned clockwise by [turns] quarter turns. With
/// [letterbox], a turned scene whose aspect differs from [size] is drawn as
/// large as fits, centred on black, instead of stretched. A video uses both
/// to keep the frame size and picture it started with: turning the display
/// orientation turns only the clock, scale and labels in it, and only a new
/// image rotation adds black bars.
///
/// Draws from a private copy of the thermal image, because the live image
/// is replaced (and disposed) by the next camera frame while this runs.
Future<ui.Image> renderScene(
  SceneData data,
  Size size, {
  int turns = 0,
  bool letterbox = false,
}) async {
  final ui.Image own = data.image.clone();
  final OverlayLayer? o = data.overlay;
  final ui.Image? ownOverlay = o?.image.clone();
  try {
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder);
    final bool odd = turns.isOdd;
    // Aspect of the scene once turned, and the box it fills in [size].
    final double turned = odd ? 1 / data.aspectRatio : data.aspectRatio;
    Size box = size;
    if (letterbox && (turned - size.aspectRatio).abs() > 0.01) {
      box = turned > size.aspectRatio
          ? Size(size.width, size.width / turned)
          : Size(size.height * turned, size.height);
      canvas.drawRect(Offset.zero & size, Paint()..color = Colors.black);
    }
    final Size inner = odd ? Size(box.height, box.width) : box;
    canvas
      ..translate(size.width / 2, size.height / 2)
      ..rotate(turns % 4 * math.pi / 2)
      ..translate(-inner.width / 2, -inner.height / 2);
    paintScene(
      canvas,
      inner,
      data.withImage(
        own,
        overlay: o == null
            ? null
            : OverlayLayer(
                image: ownOverlay!,
                centerX: o.centerX,
                centerY: o.centerY,
                width: o.width,
                mirrored: o.mirrored,
                blend: o.blend,
                strength: o.strength,
              ),
      ),
    );
    final ui.Picture picture = recorder.endRecording();
    try {
      return await picture.toImage(size.width.round(), size.height.round());
    } finally {
      picture.dispose();
    }
  } finally {
    own.dispose();
    ownOverlay?.dispose();
  }
}
