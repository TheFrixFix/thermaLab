import 'dart:math' as math;

/// The parameters of the display AGC: the automatic colour scale, linear
/// between the hottest and coldest 3x3 mean, and the readout filter. Times in seconds and temperatures in °C, so the
/// behaviour does not depend on the frame rate. The minimum span is the
/// user's display setting and not part of these.
class AgcParams {
  const AgcParams({
    this.headroom = 0.3,
    this.spanBelow = 0.2,
    this.tauGrow = 0.3,
    this.tauShrink = 0.9,
    this.deadband = 0.3,
    this.minCutoff = 0.4,
    this.beta = 0.3,
  });

  /// Room beyond the hottest and coldest reading, in °C, so they stay on
  /// the bar while an end waits inside the deadband.
  final double headroom;

  /// When the scene is narrower than the minimum span, the share of the
  /// spare room that goes below it (the rest goes above). Low values draw
  /// a plain scene dark, so warm things show bright at once.
  final double spanBelow;

  /// Time constant while an end moves outwards (the scene got wider).
  final double tauGrow;

  /// Time constant while an end moves inwards (the scene got narrower).
  final double tauShrink;

  /// An end only starts moving once its target is this far away; it then
  /// settles on the target. Stops the scale from breathing with noise.
  final double deadband;

  /// Readouts, one-euro filter: smoothing cutoff in Hz while steady.
  final double minCutoff;

  /// Readouts, one-euro filter: how much the cutoff rises per °C/s.
  final double beta;

  AgcParams copyWith({
    double? headroom,
    double? spanBelow,
    double? tauGrow,
    double? tauShrink,
    double? deadband,
    double? minCutoff,
    double? beta,
  }) => AgcParams(
    headroom: headroom ?? this.headroom,
    spanBelow: spanBelow ?? this.spanBelow,
    tauGrow: tauGrow ?? this.tauGrow,
    tauShrink: tauShrink ?? this.tauShrink,
    deadband: deadband ?? this.deadband,
    minCutoff: minCutoff ?? this.minCutoff,
    beta: beta ?? this.beta,
  );

  Map<String, Object> toJson() => <String, Object>{
    'headroom': headroom,
    'spanBelow': spanBelow,
    'tauGrow': tauGrow,
    'tauShrink': tauShrink,
    'deadband': deadband,
    'minCutoff': minCutoff,
    'beta': beta,
  };

  factory AgcParams.fromJson(Map<String, dynamic> j) {
    const AgcParams d = AgcParams();
    double number(String k, double fallback) =>
        (j[k] as num?)?.toDouble() ?? fallback;
    return AgcParams(
      headroom: number('headroom', d.headroom),
      spanBelow: number('spanBelow', d.spanBelow),
      tauGrow: number('tauGrow', d.tauGrow),
      tauShrink: number('tauShrink', d.tauShrink),
      deadband: number('deadband', d.deadband),
      minCutoff: number('minCutoff', d.minCutoff),
      beta: number('beta', d.beta),
    );
  }
}

/// Smooths a range (a colour bar's ends) over time. Each end follows its
/// per-frame target on its own with plain exponential smoothing, with its
/// own time constant outwards and inwards, and waits inside a deadband.
class DisplayAgc {
  final _End _low = _End(outwards: -1);
  final _End _high = _End(outwards: 1);

  double get low => _low.value!;
  double get high => _high.value!;
  bool get initialised => _low.value != null;

  void reset() {
    _low.reset();
    _high.reset();
  }

  /// Moves the range towards [targetLow]..[targetHigh] widened by [pad] on
  /// each side and to at least [minSpan] (placed by [AgcParams.spanBelow])
  /// over [dt] seconds, and returns it.
  (double, double) update(
    double targetLow,
    double targetHigh,
    double dt,
    AgcParams p, {
    double minSpan = 0,
    double pad = 0,
  }) {
    if (targetLow > targetHigh) {
      (targetLow, targetHigh) = (targetHigh, targetLow);
    }
    double lo = targetLow - pad;
    double hi = targetHigh + pad;
    if (hi - lo < minSpan) {
      lo -= p.spanBelow.clamp(0.0, 1.0) * (minSpan - (hi - lo));
      hi = lo + minSpan;
    }
    _low.step(lo, dt, p);
    _high.step(hi, dt, p);
    return (_low.value!, _high.value!);
  }
}

class _End {
  _End({required this.outwards});

  /// -1 for the low end (outwards is down), 1 for the high end.
  final int outwards;
  double? value;
  bool _moving = false;

  void reset() {
    value = null;
    _moving = false;
  }

  void step(double target, double dt, AgcParams p) {
    final double? v = value;
    if (v == null || dt <= 0) {
      value = target;
      return;
    }
    if (!_moving) {
      if ((target - v).abs() <= p.deadband) return;
      _moving = true;
    }
    final bool growing = (target - v) * outwards > 0;
    final double tau = math.max(1e-3, growing ? p.tauGrow : p.tauShrink);
    value = v + (target - v) * (1 - math.exp(-dt / tau));
    // Settled: wait for the next deadband crossing.
    if ((target - value!).abs() < math.max(0.02, p.deadband * 0.1)) {
      _moving = false;
    }
  }
}

/// Calms one temperature readout over time with a one-euro filter: heavy
/// smoothing while the value is steady, little lag once it really moves.
/// NaN passes through and restarts the filter.
class Readout {
  double? _value;
  double _derivative = 0;

  double? get value => _value;

  void reset() {
    _value = null;
    _derivative = 0;
  }

  double update(double x, double dt, AgcParams p) {
    final double? prev = _value;
    if (x.isNaN || prev == null || prev.isNaN || dt <= 0) {
      _value = x;
      _derivative = 0;
      return x;
    }
    // Derivative smoothed at 1 Hz, then a cutoff that rises with speed.
    final double dx = (x - prev) / dt;
    _derivative += (dx - _derivative) * _alpha(1.0, dt);
    final double cutoff = p.minCutoff + p.beta * _derivative.abs();
    _value = prev + (x - prev) * _alpha(cutoff, dt);
    return _value!;
  }

  static double _alpha(double cutoffHz, double dt) {
    final double tau = 1 / (2 * math.pi * math.max(1e-3, cutoffHz));
    return 1 / (1 + tau / dt);
  }
}

/// Hottest and coldest 3x3 mean of [counts]: the mean count of the best
/// window and the hottest (coldest) pixel inside it, so a marker lands on
/// a lone hot pixel rather than next to it. Edge pixels use clamped
/// neighbours like `spotCount`.
({int maxIndex, int maxCount, int minIndex, int minCount}) boxExtremes(
  List<int> counts,
  int w,
  int h,
) {
  // Horizontal 3-sums, then vertical.
  final List<int> rows = List<int>.filled(w * h, 0);
  for (int y = 0; y < h; y++) {
    final int o = y * w;
    for (int x = 0; x < w; x++) {
      final int l = counts[o + (x > 0 ? x - 1 : 0)];
      final int r = counts[o + (x < w - 1 ? x + 1 : w - 1)];
      rows[o + x] = l + counts[o + x] + r;
    }
  }
  int maxSum = -1;
  int minSum = 1 << 40;
  int maxI = 0;
  int minI = 0;
  for (int y = 0; y < h; y++) {
    final int up = (y > 0 ? y - 1 : 0) * w;
    final int down = (y < h - 1 ? y + 1 : h - 1) * w;
    final int o = y * w;
    for (int x = 0; x < w; x++) {
      final int s = rows[up + x] + rows[o + x] + rows[down + x];
      if (s > maxSum) {
        maxSum = s;
        maxI = o + x;
      }
      if (s < minSum) {
        minSum = s;
        minI = o + x;
      }
    }
  }
  int pick(int centre, bool hottest) {
    final int cx = centre % w;
    final int cy = centre ~/ w;
    int best = centre;
    for (int y = math.max(0, cy - 1); y <= math.min(h - 1, cy + 1); y++) {
      for (int x = math.max(0, cx - 1); x <= math.min(w - 1, cx + 1); x++) {
        final int i = y * w + x;
        if (hottest ? counts[i] > counts[best] : counts[i] < counts[best]) {
          best = i;
        }
      }
    }
    return best;
  }

  return (
    maxIndex: pick(maxI, true),
    maxCount: maxSum ~/ 9,
    minIndex: pick(minI, false),
    minCount: minSum ~/ 9,
  );
}
