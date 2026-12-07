/// Maps normalised sensor coordinates to the display after rotating the
/// image clockwise by [turns] quarter turns and, if [mirror] is set,
/// flipping it horizontally.
(double, double) sensorToDisplay(
  double u,
  double v,
  int turns, {
  bool mirror = false,
}) {
  final (double a, double b) = switch (turns % 4) {
    1 => (1 - v, u),
    2 => (1 - u, 1 - v),
    3 => (v, 1 - u),
    _ => (u, v),
  };
  return mirror ? (1 - a, b) : (a, b);
}

/// Inverse of [sensorToDisplay].
(double, double) displayToSensor(
  double a,
  double b,
  int turns, {
  bool mirror = false,
}) {
  if (mirror) a = 1 - a;
  return switch (turns % 4) {
    1 => (b, 1 - a),
    2 => (1 - a, 1 - b),
    3 => (1 - b, a),
    _ => (a, b),
  };
}

/// Turns of the picture in the reading orientation, the one in which the
/// clock, scale and labels are upright, given the picture's turns on the
/// screen ([imageTurns]) and the display orientation ([displayTurns]).
/// Turning the reading-orientation drawing by [displayTurns] puts the
/// picture back at [imageTurns]. A mirrored picture is turned the other way
/// round, since mirroring reverses the direction of a turn.
int pictureTurns(int imageTurns, int displayTurns, {bool mirror = false}) =>
    (mirror ? imageTurns + displayTurns : imageTurns - displayTurns) % 4;

/// Display orientation for a phone tilted [degrees] clockwise from upright,
/// as Android's orientation sensor reports it (-1 while it lies flat). The
/// overlays turn the other way so they stay upright. [current] is kept until
/// the tilt is within 30° of another quarter, so the display does not flip
/// back and forth when the phone is held near 45°.
int displayTurnsForTilt(int degrees, int current) {
  if (degrees < 0) return current;
  final int quarter = ((degrees + 45) ~/ 90) % 4;
  final int turns = (4 - quarter) % 4;
  if (turns == current % 4) return turns;
  int off = (degrees - quarter * 90) % 360;
  if (off > 180) off = 360 - off;
  return off <= 30 ? turns : current % 4;
}
