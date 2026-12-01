import 'dart:io';
import 'dart:typed_data';

import '../t2s/temperature_model.dart';

// Development tool: the camera's own automatic gain control as a baseline
// for the app's colour scale. Tiny1-C frames carry a picture the camera
// has already coloured (upper half, YUY2) next to the temperatures (lower
// half). Comparing the two per frame shows which temperatures the camera
// maps to dark and bright, and how fast that follows the scene.

/// The camera's own picture of a Tiny1-C frame ([rawBytes] as received,
/// upper half YUY2) as RGBA pixels for `decodeImageFromPixels`.
Uint32List nativePictureRgba(Uint8List rawBytes, int w, int h) {
  final int n = w * h;
  final Uint32List out = Uint32List(n);
  if (rawBytes.length < n * 2) return out;
  for (int i = 0; i < n; i++) {
    final int pair = (i & ~1) * 2;
    final int y = rawBytes[i * 2];
    final int u = rawBytes[pair + 1] - 128;
    final int v = rawBytes[pair + 3] - 128;
    final int r = (y + 1.402 * v).round().clamp(0, 255);
    final int g = (y - 0.344 * u - 0.714 * v).round().clamp(0, 255);
    final int b = (y + 1.772 * u).round().clamp(0, 255);
    out[i] = 0xFF000000 | (b << 16) | (g << 8) | r;
  }
  return out;
}

/// What the camera's own picture says about its gain in one frame.
class NativeAgcSample {
  const NativeAgcSample({
    required this.yMean,
    required this.yLow,
    required this.yHigh,
    required this.tempAtDark,
    required this.tempAtBright,
    required this.fitLow,
    required this.fitHigh,
    required this.r2,
    required this.tempLow,
    required this.tempHigh,
  });

  /// Mean brightness and its 1 % / 99 % percentiles (0..255).
  final double yMean;
  final double yLow;
  final double yHigh;

  /// Mean temperature of the darkest / brightest 1 % of pixels: what the
  /// camera currently shows as the bottom and top of its scale.
  final double tempAtDark;
  final double tempAtBright;

  /// Linear fit brightness = a + b * temperature, solved for the
  /// temperatures at brightness 0 and 255, and its R². Meaningful for a
  /// grey (white-hot) camera palette and a roughly linear gain.
  final double fitLow;
  final double fitHigh;
  final double r2;

  /// 0.5 % / 99.5 % percentiles of the temperatures, for reference.
  final double tempLow;
  final double tempHigh;
}

/// Compares the camera's picture in [rawBytes] with the temperatures of
/// [counts] under [table], on every second pixel in each direction.
NativeAgcSample? measureNativeAgc(
  Uint8List rawBytes,
  Uint16List counts,
  TemperatureTable table,
  int w,
  int h,
) {
  if (rawBytes.length < w * h * 2) return null;
  final List<(int, double)> px = <(int, double)>[];
  for (int y = 0; y < h; y += 2) {
    for (int x = 0; x < w; x += 2) {
      final int i = y * w + x;
      final double t = table.lookup(counts[i].clamp(0, kTableSize - 1));
      if (!t.isNaN) px.add((rawBytes[i * 2], t));
    }
  }
  if (px.length < 16) return null;

  double sy = 0, st = 0, stt = 0, sty = 0, syy = 0;
  int k = 0;
  for (final (int yv, double t) in px) {
    if (yv <= 2 || yv >= 253) continue; // clipped
    sy += yv;
    st += t;
    stt += t * t;
    sty += t * yv;
    syy += yv * yv.toDouble();
    k++;
  }
  double fitLow = double.nan, fitHigh = double.nan, r2 = double.nan;
  if (k > 8) {
    final double varT = stt / k - (st / k) * (st / k);
    final double varY = syy / k - (sy / k) * (sy / k);
    final double cov = sty / k - (st / k) * (sy / k);
    if (varT > 1e-9 && cov.abs() > 1e-9) {
      final double b = cov / varT;
      final double a = sy / k - b * st / k;
      fitLow = (0 - a) / b;
      fitHigh = (255 - a) / b;
      if (varY > 1e-9) r2 = cov * cov / (varT * varY);
    }
  }

  final List<int> ys = <int>[for (final (int yv, _) in px) yv]..sort();
  final List<double> ts = <double>[for (final (_, double t) in px) t]..sort();
  double q<T extends num>(List<T> s, double f) =>
      s[(f * (s.length - 1)).round()].toDouble();
  final double yLow = q(ys, 0.01);
  final double yHigh = q(ys, 0.99);
  double dark = 0, bright = 0;
  int nd = 0, nb = 0;
  for (final (int yv, double t) in px) {
    if (yv <= yLow) {
      dark += t;
      nd++;
    }
    if (yv >= yHigh) {
      bright += t;
      nb++;
    }
  }
  return NativeAgcSample(
    yMean: ys.reduce((int a, int b) => a + b) / ys.length,
    yLow: yLow,
    yHigh: yHigh,
    tempAtDark: nd == 0 ? double.nan : dark / nd,
    tempAtBright: nb == 0 ? double.nan : bright / nb,
    fitLow: fitLow,
    fitHigh: fitHigh,
    r2: r2,
    tempLow: q(ts, 0.005),
    tempHigh: q(ts, 0.995),
  );
}

/// Collects one row per frame while recording and writes them as CSV, to
/// plot the app's scale against the camera's over a step test.
class AgcRecorder {
  final Stopwatch _clock = Stopwatch();
  final StringBuffer _rows = StringBuffer();
  int rows = 0;
  bool get recording => _clock.isRunning;
  double get seconds => _clock.elapsedMilliseconds / 1000;

  static const String header =
      't_s,scale_low,scale_high,read_min,read_max,raw_min,raw_max,'
      't_p005,t_p995,y_mean,y_p01,y_p99,t_at_dark,t_at_bright,'
      'fit_low,fit_high,fit_r2';

  void start() {
    _rows.clear();
    rows = 0;
    _clock
      ..reset()
      ..start();
  }

  void add({
    required double scaleLow,
    required double scaleHigh,
    required double readMin,
    required double readMax,
    required double rawMin,
    required double rawMax,
    required NativeAgcSample? native,
  }) {
    if (!recording) return;
    String f(double? v) => v == null || v.isNaN ? '' : v.toStringAsFixed(3);
    final NativeAgcSample? s = native;
    _rows.writeln(
      <String>[
        f(seconds),
        f(scaleLow),
        f(scaleHigh),
        f(readMin),
        f(readMax),
        f(rawMin),
        f(rawMax),
        f(s?.tempLow),
        f(s?.tempHigh),
        f(s?.yMean),
        f(s?.yLow),
        f(s?.yHigh),
        f(s?.tempAtDark),
        f(s?.tempAtBright),
        f(s?.fitLow),
        f(s?.fitHigh),
        f(s?.r2),
      ].join(','),
    );
    rows++;
  }

  /// Stops and writes the CSV into [dir]; [note] goes into a comment line
  /// (the settings used).
  Future<File> stop(Directory dir, String note) async {
    _clock.stop();
    await dir.create(recursive: true);
    final DateTime now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final File file = File(
      '${dir.path}/agc_${now.year}${two(now.month)}${two(now.day)}_'
      '${two(now.hour)}${two(now.minute)}${two(now.second)}.csv',
    );
    await file.writeAsString('# $note\n$header\n$_rows');
    return file;
  }
}
