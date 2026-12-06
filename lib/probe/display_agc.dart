import 'dart:math' as math;

/// How fast the automatic scale follows the scene: the user's
/// choice in the settings, as the time constants of [AgcParams]. Normal is
/// the tested default; calm moves less with a hand passing the edge of the
/// view, fast follows like the camera's own gain control.
enum ScaleSpeed {
  calm(tauGrow: 0.3, tauShrink: 2.0),
  normal(tauGrow: 0.1, tauShrink: 0.9),
  fast(tauGrow: 0.05, tauShrink: 0.3);

  const ScaleSpeed({required this.tauGrow, required this.tauShrink});

  final double tauGrow;
  final double tauShrink;
}

/// The parameters of the display AGC: the automatic scale, linear
/// between the hottest and coldest 3x3 mean, and how often the printed
/// numbers change. Times in seconds and temperatures in °C, so the
/// behaviour does not depend on the frame rate. The minimum span is the
/// user's display setting and not part of these.
class AgcParams {
  const AgcParams({
    this.headroom = 0.3,
    this.spanBelow = 0.1,
    this.tauGrow = 0.1,
    this.tauShrink = 0.9,
    this.deadband = 0.3,
    this.readoutRate = 2,
    this.scaleRate = 2,
    this.scaleCatchUp = 0.05,
  });

  /// The user's settings on top of the fixed defaults.
  AgcParams.fromSettings(ScaleSpeed speed, double numberRate)
    : this(
        tauGrow: speed.tauGrow,
        tauShrink: speed.tauShrink,
        readoutRate: numberRate,
        scaleRate: numberRate,
      );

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

  /// Printed readouts (hottest, coldest, centre, points) change at most
  /// this many times per second, each time to the mean of the frames
  /// since the last change, so they stay readable and calm.
  final double readoutRate;

  /// The scale's printed numbers change at most this many times per
  /// second.
  final double scaleRate;

  /// Between those changes, a printed end of the scale jumps to the
  /// picture's range at once when it is off by more than this share of the
  /// span. The colours follow the scene every frame, so this keeps each
  /// printed number close to its colour in the picture.
  final double scaleCatchUp;
}

/// Smooths a range (a scale's ends) over time. Each end follows its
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

/// The numbers printed on screen. Each changes at most a given number of
/// times per second, however fast the value behind it moves: readouts to
/// the mean of the frames since their last change, which also calms the
/// sensor noise, the scale's ends to their latest value so they
/// match the colours. Fed once per frame; logs and exports keep every
/// frame's own value.
class PrintedNumbers {
  PrintedNumbers({double Function()? clock})
    : _clock = clock ?? _stopwatchClock();

  final double Function() _clock;
  final Map<Object, _Printed> _numbers = <Object, _Printed>{};

  static double Function() _stopwatchClock() {
    final Stopwatch w = Stopwatch()..start();
    return () => w.elapsedMicroseconds / 1e6;
  }

  /// Feeds one frame's [x] for [key] and returns the number to print. Once
  /// 1/[rate] seconds have passed since the last change it becomes the mean
  /// of the frames since then (with [average] false, [x] itself). The first
  /// value, NaN and the first value after NaN show at once, and so does
  /// every value when [rate] is 0 or [x] is more than [maxError] away from
  /// the printed number.
  double update(
    Object key,
    double x,
    double rate, {
    bool average = true,
    double maxError = double.infinity,
  }) {
    final double now = _clock();
    final _Printed? p = _numbers[key];
    if (p == null ||
        rate <= 0 ||
        x.isNaN ||
        p.shown.isNaN ||
        (x - p.shown).abs() > maxError) {
      _numbers[key] = _Printed(x, now);
      return x;
    }
    p.sum += x;
    p.count++;
    if (now - p.since >= 1 / rate) {
      p.shown = average ? p.sum / p.count : x;
      p.since = now;
      p.sum = 0;
      p.count = 0;
    }
    return p.shown;
  }

  /// Forgets every number except those whose key is in [keep].
  void retain(bool Function(Object key) keep) =>
      _numbers.removeWhere((Object k, _) => !keep(k));

  void clear() => _numbers.clear();
}

class _Printed {
  _Printed(this.shown, this.since);

  double shown;
  double since;
  double sum = 0;
  int count = 0;
}

/// Hottest and coldest 3x3 mean of [counts]: the centre and mean count of
/// the best window, and the hottest (coldest) pixel inside it, so a marker
/// lands on a lone hot pixel rather than next to it. Edge pixels use
/// clamped neighbours like `spotCount`.
({
  int maxIndex,
  int maxCentre,
  int maxCount,
  int minIndex,
  int minCentre,
  int minCount,
})
boxExtremes(List<int> counts, int w, int h) {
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
    maxCentre: maxI,
    maxCount: maxSum ~/ 9,
    minIndex: pick(minI, false),
    minCentre: minI,
    minCount: minSum ~/ 9,
  );
}
