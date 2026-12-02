// Times the noise filters on real frames, compiled ahead of time like a
// release build:
//   uv run research/tools/filter_bench_frames.py
//   dart compile exe research/tools/filter_bench.dart -o /tmp/filter_bench
//   /tmp/filter_bench testing_data/noise_analysis/frames.u16
// See research/70-noise-and-shutter.md.
// ignore_for_file: avoid_print

import 'dart:io';
import 'dart:typed_data';

/// 3x3 sigma filter on counts with the speckle rule. Output in 1/4 count
/// so the averaging keeps sub-count precision.
void sigmaFilter(Uint16List src, Uint16List dst, int w, int h, int thr, int cap) {
  final Int32List nb = Int32List(8);
  for (int y = 0; y < h; y++) {
    final int ym = y > 0 ? y - 1 : 0, yp = y < h - 1 ? y + 1 : h - 1;
    for (int x = 0; x < w; x++) {
      final int xm = x > 0 ? x - 1 : 0, xp = x < w - 1 ? x + 1 : w - 1;
      final int c = src[y * w + x];
      nb[0] = src[ym * w + xm]; nb[1] = src[ym * w + x]; nb[2] = src[ym * w + xp];
      nb[3] = src[y * w + xm]; nb[4] = src[y * w + xp];
      nb[5] = src[yp * w + xm]; nb[6] = src[yp * w + x]; nb[7] = src[yp * w + xp];
      int sum = c, cnt = 1;
      for (int k = 0; k < 8; k++) {
        final int d = nb[k] - c;
        if (d <= thr && d >= -thr) { sum += nb[k]; cnt++; }
      }
      int out4;
      if (cnt < 3) {
        // speckle candidate: median of the 8 neighbours (insertion sort)
        for (int i = 1; i < 8; i++) { final int v = nb[i]; int j = i - 1; while (j >= 0 && nb[j] > v) { nb[j + 1] = nb[j]; j--; } nb[j + 1] = v; }
        final int med2 = nb[3] + nb[4]; // 2 × median
        final int dev = 2 * c - med2;
        out4 = (dev < 2 * cap && dev > -2 * cap) ? med2 * 2 : c * 4;
      } else {
        out4 = (sum * 4 + (cnt >> 1)) ~/ cnt;
      }
      dst[y * w + x] = out4;
    }
  }
}

/// Gated per-pixel recursive filter, in place on [state] (float counts).
void temporal(Uint16List src, Float32List state, double a, double g1, double g2) {
  final double inv = 1 / (g2 - g1);
  for (int i = 0; i < src.length; i++) {
    final double d = src[i] - state[i];
    final double ad = d < 0 ? -d : d;
    double k = (ad - g1) * inv;
    k = k < 0 ? 0 : (k > 1 ? 1 : k);
    state[i] += (a + (1 - a) * k) * d;
  }
}

void subtract(Uint16List src, Int16List pattern, Uint16List dst) {
  for (int i = 0; i < src.length; i++) { dst[i] = src[i] - pattern[i]; }
}

/// Reference: the box 3x3 extremes the app already runs every frame.
int boxExtremesLike(Uint16List counts, int w, int h) {
  final Int32List rows = Int32List(w * h);
  for (int y = 0; y < h; y++) { final int o = y * w; for (int x = 0; x < w; x++) { rows[o + x] = counts[o + (x > 0 ? x - 1 : 0)] + counts[o + x] + counts[o + (x < w - 1 ? x + 1 : w - 1)]; } }
  int mx = -1;
  for (int y = 0; y < h; y++) { final int up = (y > 0 ? y - 1 : 0) * w, dn = (y < h - 1 ? y + 1 : h - 1) * w, o = y * w; for (int x = 0; x < w; x++) { final int s = rows[up + x] + rows[o + x] + rows[dn + x]; if (s > mx) mx = s; } }
  return mx;
}

void main(List<String> args) {
  const int w = 256, h = 192;
  final Uint8List bytes = File(args[0]).readAsBytesSync();
  final Uint16List all = bytes.buffer.asUint16List();
  final int nf = all.length ~/ (w * h);
  final List<Uint16List> frames = [for (int i = 0; i < nf; i++) Uint16List.sublistView(all, i * w * h, (i + 1) * w * h)];
  final Uint16List out = Uint16List(w * h), tmp = Uint16List(w * h);
  final Float32List st = Float32List(w * h)..setAll(0, frames[0].map((v) => v.toDouble()));
  final Int16List pat = Int16List(w * h);
  void time(String name, void Function(Uint16List) f) {
    for (int i = 0; i < 50; i++) { f(frames[i % nf]); }
    final Stopwatch sw = Stopwatch()..start();
    const int n = 500;
    for (int i = 0; i < n; i++) { f(frames[i % nf]); }
    print('$name: ${(sw.elapsedMicroseconds / n / 1000).toStringAsFixed(3)} ms/frame');
  }
  time('box extremes (already in the app)', (f) => boxExtremesLike(f, w, h));
  time('pattern subtract', (f) => subtract(f, pat, tmp));
  time('sigma 3x3 + speckle rule', (f) => sigmaFilter(f, out, w, h, 3, 8));
  time('gated temporal', (f) => temporal(f, st, 0.33, 1.6, 4.0));
  time('all three', (f) { subtract(f, pat, tmp); temporal(tmp, st, 0.33, 1.6, 4.0); sigmaFilter(tmp, out, w, h, 3, 8); });
}
