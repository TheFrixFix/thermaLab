import 'dart:math' as math;

/// Which per-frame values the colour scale aims at.
enum RangeSource {
  /// Low/high percentiles of the pixel temperatures.
  percentile,

  /// The hottest and coldest reading (see [ExtremeSource]), so the scale
  /// always contains the hottest/coldest labels.
  extremes,
}

/// How the hottest/coldest reading is taken from a frame.
enum ExtremeSource {
  /// Single hottest/coldest pixel: noisiest, biased outwards by noise.
  pixel,

  /// Hottest/coldest 3x3 mean, the same spot size as point readings.
  box3,
}

/// How the colour scale follows its per-frame target.
enum ScaleMotion {
  /// Jumps to the target every frame.
  none,

  /// First-order low-pass: moves a fixed share of the remaining distance.
  ema,

  /// Critically damped spring: eases in and out, no overshoot.
  spring,
}

/// How temperature readouts (hottest, coldest, centre, points) are calmed.
enum ReadoutFilter {
  none,

  /// First-order low-pass with time constant [AutoRangeParams.readoutTau].
  ema,

  /// One-euro filter: heavy smoothing while the value is steady, little lag
  /// once it really moves.
  oneEuro,
}

/// Every knob of the automatic colour scale and the readout smoothing.
/// Times are seconds, temperatures °C, so the behaviour does not depend on
/// the frame rate.
class AutoRangeParams {
  const AutoRangeParams({
    this.source = RangeSource.extremes,
    this.lowPercentile = 0.005,
    this.highPercentile = 0.995,
    this.extremes = ExtremeSource.box3,
    this.headroomFraction = 0.08,
    this.headroomAbs = 0.3,
    this.motion = ScaleMotion.spring,
    this.tauExpand = 0.5,
    this.tauContract = 3.0,
    this.deadband = 0.3,
    this.snapOutside = false,
    this.readout = ReadoutFilter.oneEuro,
    this.readoutTau = 0.5,
    this.minCutoff = 0.4,
    this.beta = 0.3,
  });

  /// The behaviour before smoothing existed: percentile scale without
  /// headroom, re-chosen every frame, unfiltered single-pixel readouts.
  static const AutoRangeParams legacy = AutoRangeParams(
    source: RangeSource.percentile,
    extremes: ExtremeSource.pixel,
    headroomFraction: 0,
    headroomAbs: 0,
    motion: ScaleMotion.none,
    deadband: 0,
    readout: ReadoutFilter.none,
  );

  final RangeSource source;
  final double lowPercentile;
  final double highPercentile;
  final ExtremeSource extremes;

  /// Margin added beyond the target on each side, as a share of its span,
  /// so a reading can rise a little before it leaves the scale.
  final double headroomFraction;

  /// Margin added beyond the target on each side, in °C.
  final double headroomAbs;

  final ScaleMotion motion;

  /// Time constant while an end moves outwards (the scene got wider).
  final double tauExpand;

  /// Time constant while an end moves inwards (the scene got narrower).
  final double tauContract;

  /// An end only starts moving once its target is this far away; it then
  /// settles on the target. Stops the scale from breathing with noise.
  final double deadband;

  /// Jump outwards at once when a reading leaves the scale, instead of
  /// gliding there.
  final bool snapOutside;

  final ReadoutFilter readout;
  final double readoutTau;

  /// One-euro: smoothing cutoff in Hz while the value is steady.
  final double minCutoff;

  /// One-euro: how much the cutoff rises per °C/s of change.
  final double beta;

  AutoRangeParams copyWith({
    RangeSource? source,
    double? lowPercentile,
    double? highPercentile,
    ExtremeSource? extremes,
    double? headroomFraction,
    double? headroomAbs,
    ScaleMotion? motion,
    double? tauExpand,
    double? tauContract,
    double? deadband,
    bool? snapOutside,
    ReadoutFilter? readout,
    double? readoutTau,
    double? minCutoff,
    double? beta,
  }) => AutoRangeParams(
    source: source ?? this.source,
    lowPercentile: lowPercentile ?? this.lowPercentile,
    highPercentile: highPercentile ?? this.highPercentile,
    extremes: extremes ?? this.extremes,
    headroomFraction: headroomFraction ?? this.headroomFraction,
    headroomAbs: headroomAbs ?? this.headroomAbs,
    motion: motion ?? this.motion,
    tauExpand: tauExpand ?? this.tauExpand,
    tauContract: tauContract ?? this.tauContract,
    deadband: deadband ?? this.deadband,
    snapOutside: snapOutside ?? this.snapOutside,
    readout: readout ?? this.readout,
    readoutTau: readoutTau ?? this.readoutTau,
    minCutoff: minCutoff ?? this.minCutoff,
    beta: beta ?? this.beta,
  );

  Map<String, Object> toJson() => <String, Object>{
    'source': source.name,
    'lowPercentile': lowPercentile,
    'highPercentile': highPercentile,
    'extremes': extremes.name,
    'headroomFraction': headroomFraction,
    'headroomAbs': headroomAbs,
    'motion': motion.name,
    'tauExpand': tauExpand,
    'tauContract': tauContract,
    'deadband': deadband,
    'snapOutside': snapOutside,
    'readout': readout.name,
    'readoutTau': readoutTau,
    'minCutoff': minCutoff,
    'beta': beta,
  };

  factory AutoRangeParams.fromJson(Map<String, dynamic> j) {
    const AutoRangeParams d = AutoRangeParams();
    T pick<T extends Enum>(List<T> values, Object? name, T fallback) =>
        values.where((T v) => v.name == name).firstOrNull ?? fallback;
    double number(String k, double fallback) =>
        (j[k] as num?)?.toDouble() ?? fallback;
    return AutoRangeParams(
      source: pick(RangeSource.values, j['source'], d.source),
      lowPercentile: number('lowPercentile', d.lowPercentile),
      highPercentile: number('highPercentile', d.highPercentile),
      extremes: pick(ExtremeSource.values, j['extremes'], d.extremes),
      headroomFraction: number('headroomFraction', d.headroomFraction),
      headroomAbs: number('headroomAbs', d.headroomAbs),
      motion: pick(ScaleMotion.values, j['motion'], d.motion),
      tauExpand: number('tauExpand', d.tauExpand),
      tauContract: number('tauContract', d.tauContract),
      deadband: number('deadband', d.deadband),
      snapOutside: j['snapOutside'] as bool? ?? d.snapOutside,
      readout: pick(ReadoutFilter.values, j['readout'], d.readout),
      readoutTau: number('readoutTau', d.readoutTau),
      minCutoff: number('minCutoff', d.minCutoff),
      beta: number('beta', d.beta),
    );
  }
}

/// Smooths the automatic colour scale over time. Each end follows its
/// per-frame target on its own, faster outwards than inwards by default,
/// like a camera's automatic gain control.
class AutoRange {
  final _End _low = _End(outwards: -1);
  final _End _high = _End(outwards: 1);

  double get low => _low.value!;
  double get high => _high.value!;
  bool get initialised => _low.value != null;

  void reset() {
    _low.reset();
    _high.reset();
  }

  /// Moves the scale towards [targetLow]..[targetHigh] (the readings, before
  /// headroom and minimum span) over [dt] seconds and returns it.
  (double, double) update(
    double targetLow,
    double targetHigh,
    double dt,
    AutoRangeParams p, {
    double minSpan = 0,
  }) {
    if (targetLow > targetHigh) {
      (targetLow, targetHigh) = (targetHigh, targetLow);
    }
    final double span = targetHigh - targetLow;
    final double pad = span * p.headroomFraction + p.headroomAbs;
    double lo = targetLow - pad;
    double hi = targetHigh + pad;
    if (hi - lo < minSpan) {
      final double mid = (hi + lo) / 2;
      lo = mid - minSpan / 2;
      hi = mid + minSpan / 2;
    }
    _low.step(lo, targetLow, dt, p);
    _high.step(hi, targetHigh, dt, p);
    return (_low.value!, _high.value!);
  }
}

class _End {
  _End({required this.outwards});

  /// -1 for the low end (outwards is down), 1 for the high end.
  final int outwards;
  double? value;
  double _velocity = 0;
  bool _moving = false;

  void reset() {
    value = null;
    _velocity = 0;
    _moving = false;
  }

  /// [target] includes headroom, [reading] is the bare value it came from.
  void step(double target, double reading, double dt, AutoRangeParams p) {
    final double? v = value;
    if (v == null || p.motion == ScaleMotion.none || dt <= 0) {
      value = target;
      _velocity = 0;
      return;
    }
    // A reading outside the scale.
    if (p.snapOutside && (reading - v) * outwards > 0) {
      value = target;
      _velocity = 0;
      _moving = false;
      return;
    }
    final double distance = (target - v).abs();
    if (!_moving) {
      if (distance <= p.deadband) {
        _velocity = 0;
        return;
      }
      _moving = true;
    }
    final bool expanding = (target - v) * outwards > 0;
    final double tau = math.max(1e-3, expanding ? p.tauExpand : p.tauContract);
    switch (p.motion) {
      case ScaleMotion.none:
        value = target;
      case ScaleMotion.ema:
        value = v + (target - v) * (1 - math.exp(-dt / tau));
      case ScaleMotion.spring:
        value = _smoothDamp(v, target, dt, tau);
    }
    // Settled: wait for the next deadband crossing.
    if ((target - value!).abs() < math.max(0.02, p.deadband * 0.1) &&
        _velocity.abs() < 0.05) {
      _moving = false;
    }
  }

  /// Critically damped spring (the usual "SmoothDamp" integration), which
  /// reaches about 60 % of a step after [tau] seconds.
  double _smoothDamp(double current, double target, double dt, double tau) {
    final double omega = 2 / tau;
    final double x = omega * dt;
    final double decay = 1 / (1 + x + 0.48 * x * x + 0.235 * x * x * x);
    final double change = current - target;
    final double temp = (_velocity + omega * change) * dt;
    _velocity = (_velocity - omega * temp) * decay;
    return target + (change + temp) * decay;
  }
}

/// Calms one temperature readout over time. NaN passes through and
/// restarts the filter.
class Readout {
  double? _value;
  double _derivative = 0;

  double? get value => _value;

  void reset() {
    _value = null;
    _derivative = 0;
  }

  double update(double x, double dt, AutoRangeParams p) {
    final double? prev = _value;
    if (x.isNaN || prev == null || prev.isNaN || dt <= 0) {
      _value = x;
      _derivative = 0;
      return x;
    }
    switch (p.readout) {
      case ReadoutFilter.none:
        _value = x;
      case ReadoutFilter.ema:
        _value =
            prev +
            (x - prev) * (1 - math.exp(-dt / math.max(1e-3, p.readoutTau)));
      case ReadoutFilter.oneEuro:
        // Derivative smoothed at 1 Hz, then a cutoff that rises with speed.
        final double dx = (x - prev) / dt;
        _derivative += (dx - _derivative) * _alpha(1.0, dt);
        final double cutoff = p.minCutoff + p.beta * _derivative.abs();
        _value = prev + (x - prev) * _alpha(cutoff, dt);
    }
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
