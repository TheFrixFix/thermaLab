import 'dart:math' as math;
import 'dart:typed_data';

import '../t2s/flat_field.dart';
import '../t2s/shutter_correction.dart';
import '../t2s/t2s_frame.dart';
import '../t2s/temperature_model.dart';
import 'display_agc.dart';
import 'noise_filter.dart';

enum DisplaySource { temperature, correctedCounts, rawCounts }

/// Statistics of one processed frame.
class FrameStats {
  const FrameStats({
    required this.minCount,
    required this.maxCount,
    required this.meanCount,
    required this.stdDev,
    required this.centerCount,
    required this.minTemp,
    required this.maxTemp,
    required this.centerTemp,
    required this.centerTempAlt,
    required this.pointTempAlt,
    required this.pointCount,
    required this.pointTemp,
    required this.hottest,
    required this.coldest,
    required this.nanCount,
    required this.scaleLow,
    required this.scaleHigh,
  });

  /// Coldest and hottest 3x3 mean, the counts behind [minTemp] and
  /// [maxTemp].
  final int minCount;
  final int maxCount;
  final double meanCount;
  final double stdDev;
  final int centerCount;
  final double minTemp;
  final double maxTemp;
  final double centerTemp;

  /// Same spots evaluated with the other [ShutterSource], for comparison.
  final double centerTempAlt;
  final double? pointTempAlt;
  final int? pointCount;
  final double? pointTemp;
  final (int, int) hottest;
  final (int, int) coldest;
  final int nanCount;
  final double scaleLow;
  final double scaleHigh;
}

/// How the scale is chosen; part of the display settings.
typedef ScaleOptions = ({
  bool fixedScale,
  double fixedMin,
  double fixedMax,
  double minSpan,
});

/// Turns decoded frames into corrected counts, temperatures, statistics,
/// scale and hottest/coldest markers. Pure Dart (no Flutter, no USB)
/// so it can be unit tested; building the picture happens in the caller.
///
/// Stateful only where the result depends on earlier frames (markers,
/// smoothed scale and readouts) and to keep the latest results for readers
/// between frames.
class FrameProcessor {
  FrameProcessor({double Function()? clock})
    : _clock = clock ?? _stopwatchSeconds();

  static double Function() _stopwatchSeconds() {
    final Stopwatch w = Stopwatch()..start();
    return () => w.elapsedMicroseconds / 1e6;
  }

  /// Seconds since some fixed start; frame spacing for the smoothing.
  final double Function() _clock;
  double? _lastTime;

  /// The scale over time.
  final DisplayAgc displayAgc = DisplayAgc();

  /// Smooths the picture, not the measurements.
  final NoiseFilter _noiseFilter = NoiseFilter();

  /// Threshold and speckle limit of the noise filter in °C and how often
  /// it runs, as of the latest picture it filtered; null while it is off
  /// or the frame is shown by counts.
  double? noiseThreshold;
  double? noiseSpeckleCap;
  int? noisePasses;

  /// Whether the latest frame asked for a filtered picture, so the noise
  /// estimate starts afresh when the filter comes back on.
  bool _filterActive = false;

  /// Seconds since the noise filter last ran, across undrawn frames.
  double _filterDt = 0;

  /// Temperatures of the picture, reused from frame to frame.
  Float32List _picture = Float32List(0);

  /// The numbers as printed on screen, see [PrintedNumbers].
  late final PrintedNumbers _printed = PrintedNumbers(clock: _clock);

  /// Printed readings of the coldest and hottest markers' spots: the mean
  /// of the 3x3 window each marker holds on to, not the best window
  /// anywhere in the frame, so the label describes the spot the marker
  /// shows.
  double printedMin = double.nan;
  double printedMax = double.nan;
  double printedCentre = double.nan;
  double printedScaleLow = 0;
  double printedScaleHigh = 1;

  /// Printed temperatures of the spots passed to [process], by id.
  final Map<int, double> printedSpots = <int, double>{};

  /// Temperatures of the spots passed to [process] in the latest frame.
  final Map<int, double> spotTemps = <int, double>{};

  /// Where each spot sat in the latest frame. Part of its printed key, so
  /// a moved point shows its new spot at once instead of averaging in the
  /// old one.
  final Map<int, (int, int)> _spotAt = <int, (int, int)>{};

  /// Hottest/coldest reading of the latest frame (3x3 means), in °C;
  /// what the scale's ends aim at.
  double rawMinTemp = double.nan;
  double rawMaxTemp = double.nan;

  /// A new hottest/coldest pixel takes over only if it beats the current
  /// one by this much.
  static const double markerHysteresis = 0.2;

  /// Fraction of the remaining distance a marker moves per frame.
  static const double markerSmoothing = 0.35;

  TemperatureTable? table;

  /// Shutter-corrected counts before the lens shading correction, used to
  /// measure the shading.
  Uint16List? preFlatCounts;
  Uint16List? processedCounts;
  FrameStats? stats;

  /// Scale of the latest frame, in °C.
  double scaleLow = 0;
  double scaleHigh = 1;

  /// Hottest/coldest marker positions in sensor pixels, smoothed so they
  /// glide instead of jumping across evenly warm areas.
  (double, double)? hotMarker;
  (double, double)? coldMarker;

  /// Where each marker heads: the hottest (coldest) pixel of its spot.
  (int, int)? _hotTarget;
  (int, int)? _coldTarget;

  /// Centre of each marker's spot, the 3x3 window a new extreme must beat.
  (int, int)? _hotBox;
  (int, int)? _coldBox;

  /// Readings of the markers' spots (their 3x3 windows) in the latest
  /// frame, in °C.
  double _hotBoxTemp = double.nan;
  double _coldBoxTemp = double.nan;

  /// Forgets the latest results and marker positions (on disconnect).
  /// [scaleLow], [scaleHigh] and [preFlatCounts] are kept.
  void reset() {
    hotMarker = null;
    coldMarker = null;
    _hotTarget = null;
    _coldTarget = null;
    _hotBox = null;
    _coldBox = null;
    _hotBoxTemp = double.nan;
    _coldBoxTemp = double.nan;
    processedCounts = null;
    table = null;
    stats = null;
    _lastTime = null;
    displayAgc.reset();
    _noiseFilter.reset();
    noiseThreshold = null;
    noiseSpeckleCap = null;
    noisePasses = null;
    _filterActive = false;
    _filterDt = 0;
    _printed.clear();
    spotTemps.clear();
    _spotAt.clear();
    printedSpots.clear();
  }

  /// Processes one frame and returns what to draw: [picture], the
  /// temperatures to colour over [scaleLow]..[scaleHigh], noise filtered
  /// at [noiseFilter] unless that is off; or, when the frame is shown by counts, null
  /// and the counts in shown (auto-ranged by the caller). The picture is a
  /// buffer the next call overwrites, so colour it before then.
  ///
  /// With [draw] false the caller will not draw this frame: everything
  /// else is computed, but no picture is built or filtered and picture is
  /// null.
  ///
  /// [agc] decides how the scale follows the scene and how often the
  /// printed numbers change; [spots] are extra readouts (measurement
  /// points by id), see [spotTemps] and [printedSpots].
  ({Uint16List shown, Float32List? picture}) process(
    T2sFrame f, {
    required ModelSettings settings,
    required ShutterCorrection? correction,
    required bool anchorToModel,
    required FlatField? flatField,
    required bool flatFieldEnabled,
    required (int, int)? point,
    required DisplaySource displaySource,
    required ScaleOptions scale,
    AgcParams agc = const AgcParams(),
    Map<int, (int, int)> spots = const <int, (int, int)>{},
    NoiseFiltering noiseFilter = NoiseFiltering.off,
    bool draw = true,
  }) {
    final double now = _clock();
    final double dt = _lastTime == null
        ? 0
        : (now - _lastTime!).clamp(0.0, 0.5).toDouble();
    _lastTime = now;
    final TemperatureTable t = tableFor(f, settings);
    table = t;
    final bool useCorrection =
        settings.revision == HardwareRevision.v2 && correction != null;
    // Anchor the closed-shutter level where the model expects the shutter
    // temperature, instead of at the drifting reference mean.
    Uint16List counts = useCorrection
        ? correction.apply(
            f.counts,
            level: anchorToModel ? t.shutterLevel : null,
          )
        : f.counts;
    preFlatCounts = counts;
    final FlatField? ff = flatField;
    if (flatFieldEnabled &&
        ff != null &&
        ff.width == f.width &&
        ff.height == f.height) {
      counts = ff.apply(counts);
    }
    processedCounts = counts;
    final TemperatureTable alt = f.meta == null
        ? t
        : TemperatureTable.build(
            f.meta!,
            f.profile!,
            settings.copyWith(
              shutterSource: settings.shutterSource == ShutterSource.register
                  ? ShutterSource.fpa
                  : ShutterSource.register,
            ),
          );

    final int n = f.width * f.height;
    double sum = 0;
    double sumSq = 0;
    final Uint32List histogram = Uint32List(kTableSize);
    for (int i = 0; i < n; i++) {
      final int v = counts[i].clamp(0, kTableSize - 1);
      histogram[v]++;
      sum += v;
      sumSq += v.toDouble() * v;
    }
    final double mean = sum / n;
    final double std = math.sqrt(math.max(0, sumSq / n - mean * mean));

    // Robust count range, for the scale of the count displays.
    final int lowCount = percentile(histogram, n, 0.005);
    final int highCount = percentile(histogram, n, 0.995);

    // Hottest/coldest reading: 3x3 mean, the same spot size as points.
    final b = boxExtremes(counts, f.width, f.height);
    final int hotI = b.maxIndex;
    final int coldI = b.minIndex;
    rawMinTemp = t.lookup(b.minCount);
    rawMaxTemp = t.lookup(b.maxCount);

    final (int, int) center = (f.width ~/ 2, f.height ~/ 2);
    final int centerCount = spotCount(counts, f.width, f.height, center);
    int? pointCount;
    if (point != null) {
      pointCount = spotCount(counts, f.width, f.height, point);
    }

    final bool showTemp =
        displaySource == DisplaySource.temperature &&
        !t.lookup(centerCount).isNaN;
    final bool fixedScale = scale.fixedScale && scale.fixedMax > scale.fixedMin;
    if (fixedScale) {
      scaleLow = scale.fixedMin;
      scaleHigh = scale.fixedMax;
      displayAgc.reset();
    } else if (rawMinTemp.isNaN || rawMaxTemp.isNaN) {
      // Keep the last scale; without one, let NaN show as before.
      if (!displayAgc.initialised) {
        scaleLow = rawMinTemp;
        scaleHigh = rawMaxTemp;
      }
    } else {
      final (double lo, double hi) = displayAgc.update(
        rawMinTemp,
        rawMaxTemp,
        dt,
        agc,
        minSpan: scale.minSpan,
        pad: agc.headroom,
      );
      scaleLow = lo;
      scaleHigh = hi;
    }
    _trackExtremes(counts, f.width, f.height, t, b);

    final double centerTemp = t.lookup(centerCount);
    spotTemps.clear();
    _spotAt
      ..clear()
      ..addAll(spots);
    spots.forEach((int id, (int, int) at) {
      spotTemps[id] = t.lookup(spotCount(counts, f.width, f.height, at));
    });
    _print(agc, centerTemp, fixedScale: fixedScale);

    stats = FrameStats(
      minCount: b.minCount,
      maxCount: b.maxCount,
      meanCount: mean,
      stdDev: std,
      centerCount: centerCount,
      minTemp: rawMinTemp,
      maxTemp: rawMaxTemp,
      centerTemp: centerTemp,
      centerTempAlt: alt.lookup(centerCount),
      pointTempAlt: pointCount == null ? null : alt.lookup(pointCount),
      pointCount: pointCount,
      pointTemp: pointCount == null ? null : t.lookup(pointCount),
      hottest: (hotI % f.width, hotI ~/ f.width),
      coldest: (coldI % f.width, coldI ~/ f.width),
      nanCount: t.nanCount,
      scaleLow: showTemp ? scaleLow : lowCount.toDouble(),
      scaleHigh: showTemp ? scaleHigh : highCount.toDouble(),
    );

    final Uint16List shown = displaySource == DisplaySource.rawCounts
        ? f.counts
        : counts;
    final bool filter = noiseFilter != NoiseFiltering.off && showTemp;
    if (filter && !_filterActive) _noiseFilter.reset();
    _filterActive = filter;
    _filterDt += dt;
    if (!filter) {
      noiseThreshold = null;
      noiseSpeckleCap = null;
      noisePasses = null;
    }
    if (!showTemp || !draw) return (shown: shown, picture: null);
    if (_picture.length != n) _picture = Float32List(n);
    final Float32List values = t.values;
    for (int i = 0; i < n; i++) {
      _picture[i] = values[counts[i].clamp(0, kTableSize - 1)];
    }
    if (!filter) return (shown: shown, picture: _picture);
    final Float32List picture = _noiseFilter.apply(
      _picture,
      f.width,
      f.height,
      _filterDt,
      level: noiseFilter,
    );
    _filterDt = 0;
    noiseThreshold = _noiseFilter.threshold;
    noiseSpeckleCap = _noiseFilter.speckleCap;
    noisePasses = noiseFilter.passes;
    return (shown: shown, picture: picture);
  }

  /// Feeds this frame's readouts and scale ends to [_printed]. A fixed
  /// scale is the user's own and shows at once; it keeps no printed
  /// entry, so the automatic scale after it also shows at once instead of
  /// holding the fixed ends until its next change.
  void _print(AgcParams agc, double centerTemp, {required bool fixedScale}) {
    final double rate = agc.readoutRate;
    // Keyed by the spot like the points below: when a marker moves to
    // another spot its label shows that spot at once instead of averaging
    // in the old one.
    final Object coldKey = (#coldest, _coldBox);
    final Object hotKey = (#hottest, _hotBox);
    printedMin = _printed.update(coldKey, _coldBoxTemp, rate);
    printedMax = _printed.update(hotKey, _hotBoxTemp, rate);
    printedCentre = _printed.update(#centre, centerTemp, rate);
    printedSpots.clear();
    final Set<Object> liveKeys = <Object>{coldKey, hotKey};
    spotTemps.forEach((int id, double v) {
      final Object key = (#spot, id, _spotAt[id]);
      liveKeys.add(key);
      printedSpots[id] = _printed.update(key, v, rate);
    });
    _printed.retain(
      (Object k) => k is Symbol
          ? !(fixedScale && (k == #scaleLow || k == #scaleHigh))
          : liveKeys.contains(k),
    );
    if (fixedScale) {
      printedScaleLow = scaleLow;
      printedScaleHigh = scaleHigh;
      return;
    }
    final double maxError = (scaleHigh - scaleLow) * agc.scaleCatchUp;
    printedScaleLow = _printed.update(
      #scaleLow,
      scaleLow,
      agc.scaleRate,
      average: false,
      maxError: maxError,
    );
    printedScaleHigh = _printed.update(
      #scaleHigh,
      scaleHigh,
      agc.scaleRate,
      average: false,
      maxError: maxError,
    );
  }

  /// Moves the hottest/coldest markers: a new extreme only takes over when
  /// its 3x3 mean beats the current spot's by [markerHysteresis], and the
  /// drawn position glides towards its target. Both means are taken over
  /// the best window, not around the peak pixel inside it, so single-pixel
  /// noise does not move the markers and a peak on a window's edge does
  /// not hide a hotter spot.
  void _trackExtremes(
    Uint16List counts,
    int width,
    int height,
    TemperatureTable t,
    ({
      int maxIndex,
      int maxCentre,
      int maxCount,
      int minIndex,
      int minCentre,
      int minCount,
    })
    b,
  ) {
    (int, int) at(int i) => (i % width, i ~/ width);
    double tempAt((int, int) p) =>
        t.lookup(spotCount(counts, width, height, p));
    final (int, int)? hot = _hotBox;
    if (hot == null || t.lookup(b.maxCount) - tempAt(hot) > markerHysteresis) {
      _hotBox = at(b.maxCentre);
      _hotTarget = at(b.maxIndex);
    }
    final (int, int)? cold = _coldBox;
    if (cold == null ||
        tempAt(cold) - t.lookup(b.minCount) > markerHysteresis) {
      _coldBox = at(b.minCentre);
      _coldTarget = at(b.minIndex);
    }
    _hotBoxTemp = tempAt(_hotBox!);
    _coldBoxTemp = tempAt(_coldBox!);
    hotMarker = _glide(hotMarker, _hotTarget!);
    coldMarker = _glide(coldMarker, _coldTarget!);
  }

  static (double, double) _glide((double, double)? from, (int, int) to) {
    if (from == null) return (to.$1.toDouble(), to.$2.toDouble());
    return (
      from.$1 + (to.$1 - from.$1) * markerSmoothing,
      from.$2 + (to.$2 - from.$2) * markerSmoothing,
    );
  }

  /// Temperature of the 3x3 neighbourhood around a sensor pixel of [f],
  /// read from the latest processed counts.
  double? temperatureAt(T2sFrame? f, int x, int y) {
    final Uint16List? counts = processedCounts;
    final TemperatureTable? t = table;
    if (f == null || counts == null || t == null) return null;
    return t.lookup(spotCount(counts, f.width, f.height, (x, y)));
  }

  /// Per-pixel temperatures of the latest frame in 1/50 °C (sensor
  /// orientation), -32768 where the model has no value. Used by the web
  /// viewer, which colours the image itself.
  Int16List? temperatureGrid() {
    final Uint16List? counts = processedCounts;
    final TemperatureTable? t = table;
    if (counts == null || t == null) return null;
    final Int16List lut = Int16List(kTableSize);
    for (int c = 0; c < kTableSize; c++) {
      final double v = t.values[c];
      lut[c] = v.isNaN ? -32768 : (v * 50).round().clamp(-32767, 32767);
    }
    final Int16List out = Int16List(counts.length);
    for (int i = 0; i < counts.length; i++) {
      out[i] = lut[counts[i].clamp(0, kTableSize - 1)];
    }
    return out;
  }
}

/// Count-to-°C table for a frame: the radiometric model for Xtherm
/// cameras, a plain linear table for cameras that deliver temperatures.
TemperatureTable tableFor(T2sFrame f, ModelSettings s) => f.meta == null
    ? TemperatureTable.linear(s)
    : TemperatureTable.build(f.meta!, f.profile!, s);

/// Smallest count whose cumulative share of [total] exceeds [q].
int percentile(Uint32List histogram, int total, double q) {
  final int target = (total * q).round();
  int acc = 0;
  for (int i = 0; i < histogram.length; i++) {
    acc += histogram[i];
    if (acc > target) return i;
  }
  return histogram.length - 1;
}

/// Mean count of the 3x3 neighbourhood around [at].
int spotCount(Uint16List counts, int w, int h, (int, int) at) {
  int sum = 0;
  int k = 0;
  for (int dy = -1; dy <= 1; dy++) {
    for (int dx = -1; dx <= 1; dx++) {
      final int x = (at.$1 + dx).clamp(0, w - 1);
      final int y = (at.$2 + dy).clamp(0, h - 1);
      sum += counts[y * w + x];
      k++;
    }
  }
  return sum ~/ k;
}
