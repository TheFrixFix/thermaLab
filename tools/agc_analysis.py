# /// script
# requires-python = ">=3.11"
# dependencies = ["numpy>=1.26", "matplotlib>=3.8"]
# ///
"""Compare the camera's own gain control with the app's display AGC.

Reads a raw recording made with "Record raw frames" in the app's display
AGC panel (a folder with info.json, frames.bin, temps.bin, frames.csv) and
writes into <folder>/analysis/:

  summary.txt     timing, camera mapping model, stability, step responses
  per_frame.csv   per-frame numbers behind the plots
  ranges.png      scene, camera range, Old scale and app scale over time
  points.png      brightness at the fixed test spots over time
  mapping.png     camera brightness against temperature at a few moments
  steps.png       each step normalised: scene, camera, Old, app

Three pictures are compared on the same frames:
  camera  the camera's own picture (Tiny1-C upper frame half)
  Old     the app before display AGC, replayed: each frame stretched
          linearly between its 0.5 % and 99.5 % temperatures
  app     the app as recorded, with the display AGC settings in info.json

Usage:
  uv run tools/agc_analysis.py <recording folder> [--step 2] [--stride 5]
"""

from __future__ import annotations

import argparse
import csv
import json
import sys
import warnings
from collections import Counter
from dataclasses import dataclass
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
warnings.filterwarnings("ignore", r"All-NaN|Mean of empty|invalid value",
                        RuntimeWarning)
import matplotlib.pyplot as plt
import numpy as np

KELVIN = 273.15

# Brightness where the camera's range is read off its curve: about 5 % and
# 95 % of full scale.
Y_LOW, Y_HIGH = 13.0, 242.0

# Plateau histogram equalisation search: histogram bin in camera units
# (1/64 K) and plateau limits in pixels per bin. The last one is
# effectively no plateau (full equalisation).
HE_BIN = 4
PLATEAUS = [1, 2, 5, 10, 20, 50, 100, 200, 500, 100000]

COLOURS = {"scene": "0.6", "camera": "C3", "Old": "C2", "app": "C0"}


# ---------------------------------------------------------------------------
# Loading
# ---------------------------------------------------------------------------


@dataclass
class Recording:
    folder: Path
    info: dict
    t: np.ndarray
    meta: dict[str, np.ndarray]
    app_temp: np.ndarray  # (n, h, w) °C after the app's corrections
    cam_y: np.ndarray | None  # (n, h, w) camera brightness 0..255
    cam_uv: np.ndarray | None  # (n, 2) mean |U-128|, |V-128|
    cam_k: np.ndarray | None  # (n, h, w) camera's own temperature, 1/64 K
    palette: np.ndarray  # (256, 3) app palette RGB

    @property
    def n(self) -> int:
        return len(self.t)

    @property
    def cam_temp(self) -> np.ndarray:
        return self.cam_k / 64.0 - KELVIN


def load(folder: Path) -> Recording:
    info = json.loads((folder / "info.json").read_text())
    w, h = int(info["width"]), int(info["height"])
    raw_len = int(info["rawFrameBytes"])
    with open(folder / "frames.csv", newline="") as f:
        rows = list(csv.DictReader(f))
    meta = {
        k: np.array([float(r[k]) if r[k] != "" else np.nan for r in rows])
        for k in (rows[0] if rows else {})
    }
    raw = np.fromfile(folder / "frames.bin", dtype=np.uint8)
    temps = np.fromfile(folder / "temps.bin", dtype="<i2")
    n = min(len(rows), raw.size // raw_len, temps.size // (w * h))
    raw = raw[: n * raw_len].reshape(n, raw_len)
    app_temp = temps[: n * w * h].reshape(n, h, w).astype(np.float32)
    app_temp[app_temp == -32768] = np.nan
    app_temp /= 50.0
    meta = {k: v[:n] for k, v in meta.items()}

    cam_y = cam_uv = cam_k = None
    if info.get("family") == "tiny1c" and raw_len >= w * h * 4:
        half = w * h * 2
        pic = raw[:, :half]
        cam_y = pic[:, 0::2].reshape(n, h, w).astype(np.float32)
        u = pic[:, 1::4].astype(np.float32) - 128
        v = pic[:, 3::4].astype(np.float32) - 128
        cam_uv = np.stack([np.abs(u).mean(1), np.abs(v).mean(1)], axis=1)
        cam_k = raw[:, half : 2 * half].copy().view("<u2").reshape(n, h, w)
        cam_k = cam_k.astype(np.int32)

    rgba = np.array(info["paletteRgba"], dtype=np.uint32)
    palette = np.stack(
        [rgba & 0xFF, (rgba >> 8) & 0xFF, (rgba >> 16) & 0xFF], axis=1
    ).astype(np.float32)
    return Recording(folder, info, meta["t_s"], meta, app_temp, cam_y, cam_uv,
                     cam_k, palette)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------


def levels(temp: np.ndarray, lo, hi) -> np.ndarray:
    """Colour bar position 0..255, as the app draws it."""
    span = np.maximum(np.asarray(hi) - np.asarray(lo), 0.5)
    return np.clip(np.round((temp - lo) / span * 255), 0, 255)


def luma(rgb: np.ndarray) -> np.ndarray:
    return 0.299 * rgb[..., 0] + 0.587 * rgb[..., 1] + 0.114 * rgb[..., 2]


def blur3(a: np.ndarray) -> np.ndarray:
    h, w = a.shape
    p = np.pad(a, 1, mode="edge")
    return sum(p[dy:dy + h, dx:dx + w] for dy in range(3) for dx in range(3)) / 9


def spot(a: np.ndarray, x: int, y: int) -> np.ndarray:
    """3x3 mean around (x, y) for every frame of a (n, h, w) array."""
    h, w = a.shape[1:]
    xs = np.clip(np.arange(x - 1, x + 2), 0, w - 1)
    ys = np.clip(np.arange(y - 1, y + 2), 0, h - 1)
    return np.nanmean(a[:, ys][:, :, xs].reshape(a.shape[0], -1), axis=1)


def median3(x: np.ndarray) -> np.ndarray:
    if x.size < 3:
        return x.copy()
    p = np.pad(x, 1, mode="edge")
    return np.median(np.stack([p[:-2], p[1:-1], p[2:]]), axis=0)


def r2(y: np.ndarray, x: np.ndarray) -> float:
    """R² of the best affine fit y ~ a + b x."""
    a = np.stack([np.ones_like(x), x], axis=1)
    c, *_ = np.linalg.lstsq(a, y, rcond=None)
    sst = ((y - y.mean()) ** 2).sum()
    return float(1 - ((y - a @ c) ** 2).sum() / sst) if sst > 0 else float("nan")


def fmt(v, digits: int = 2) -> str:
    return "–" if v is None or not np.isfinite(v) else f"{v:.{digits}f}"


# ---------------------------------------------------------------------------
# Camera mapping
# ---------------------------------------------------------------------------


def camera_range(temp: np.ndarray, y: np.ndarray) -> tuple[float, float]:
    """Temperatures the camera shows at brightness Y_LOW and Y_HIGH, read off
    its measured curve (0.1 °C bins, made monotonic). Works for any curve
    shape. When the picture does not reach that brightness (the range
    reaches beyond the scene) or the level falls in a temperature gap
    without pixels, the end is extrapolated from the nearest part of the
    curve that has pixels."""
    t = temp.ravel()
    yy = y.ravel()
    b = np.floor((t - t.min()) / 0.1).astype(int)
    cnt = np.bincount(b)
    occupied = cnt > 0
    mean_y = np.bincount(b, weights=yy)[occupied] / cnt[occupied]
    centre = t.min() + (np.nonzero(occupied)[0] + 0.5) * 0.1
    mono = np.maximum.accumulate(mean_y)

    def extrapolate(level: float, part: slice) -> float:
        """Extends the line through the curve bins in `part` to `level`."""
        c, yv = centre[part], mono[part]
        if len(c) < 3 or np.ptp(yv) < 1:
            return float("nan")
        slope, icpt = np.polyfit(c, yv, 1)
        return float((level - icpt) / slope) if slope > 0 else float("nan")

    m = max(3, len(centre) // 5)

    def at(level: float, top: bool) -> float:
        hit = np.nonzero(mono >= level)[0]
        if not hit.size:  # never that bright: range reaches above the scene
            return extrapolate(level, slice(-m, None))
        i = hit[0]
        if i == 0:
            if mono[0] > level + 5:  # never that dark
                return extrapolate(level, slice(0, m))
            return float(centre[0])
        if centre[i] - centre[i - 1] > 1.0:
            # The level falls in a gap without pixels (an object far hotter
            # or colder than the rest): extend the side that has pixels.
            if top:
                return extrapolate(level, slice(max(0, i - m), i))
            return extrapolate(level, slice(i, i + m))
        y0, y1 = mono[i - 1], mono[i]
        return float(centre[i - 1] + (centre[i] - centre[i - 1])
                     * (level - y0) / max(y1 - y0, 1e-6))

    return at(Y_LOW, top=False), at(Y_HIGH, top=True)


def equalised(k: np.ndarray, plateau: float, bin_width: int = HE_BIN) -> np.ndarray:
    """Plateau histogram equalisation of raw values k, 0..1."""
    b = (k - k.min()) // bin_width
    hist = np.minimum(np.bincount(b.ravel()).astype(np.float64), plateau)
    cdf = np.cumsum(hist)
    cdf = (cdf - cdf[0]) / max(cdf[-1] - cdf[0], 1)
    return cdf[b]


@dataclass
class ModelFit:
    separation: float  # how differently linear and equalised predict
    linear: float  # R², linear stretch between best percentile clips
    clip: float  # that clip, % at each end
    full_he: float  # R², histogram equalisation without plateau
    plateau_he: float  # R², best plateau
    plateau: float  # that plateau, pixels per bin
    by_plateau: dict[float, float]


def fit_models(k: np.ndarray, y: np.ndarray) -> ModelFit | None:
    """Fits the candidate mappings to one frame, on 3x3-blurred pictures so
    the camera's edge sharpening does not count against a model."""
    if np.ptp(k) < 64:  # less than 1 °C of contrast
        return None
    t = k / 64.0 - KELVIN
    yb = blur3(y).ravel()
    rank = equalised(k, 1e12, 1).ravel()
    separation = 1 - float(np.corrcoef(t.ravel(), rank)[0, 1] ** 2)
    best_lin = (-9.0, 0.0)
    for q in (0, 0.1, 0.5, 1, 2, 5):
        lo, hi = np.percentile(t, [q, 100 - q])
        x = np.clip((t - lo) / max(hi - lo, 1e-3), 0, 1)
        best_lin = max(best_lin, (r2(yb, blur3(x).ravel()), q))
    by_plateau = {p: r2(yb, blur3(equalised(k, p)).ravel()) for p in PLATEAUS}
    best_p = max(by_plateau, key=lambda p: by_plateau[p])
    return ModelFit(separation, best_lin[0], best_lin[1], by_plateau[PLATEAUS[-1]],
                    by_plateau[best_p], best_p, by_plateau)


# ---------------------------------------------------------------------------
# Steps, still periods, responses
# ---------------------------------------------------------------------------


def find_steps(t, x, size: float) -> list[int]:
    """Frames where x changes by more than `size` within half a second."""
    xs = median3(x)
    events, last_t = [], -1e9
    for i in range(len(t)):
        j = np.searchsorted(t, t[i] + 0.5)
        if j >= len(t):
            break
        if abs(xs[j] - xs[i]) > size and t[i] - last_t > 1.0:
            half = (xs[i] + xs[j]) / 2
            sign = np.sign(xs[j] - xs[i])
            k = i + int(np.argmax((xs[i:j + 1] - half) * sign > 0))
            events.append(k)
            last_t = t[k]
    return events


def still_periods(t, lo, hi, tol: float = 0.5, min_len: float = 1.5):
    """Runs where the scene's coldest and hottest stay within ±tol °C."""
    out, start = [], 0
    for i in range(1, len(t) + 1):
        if i < len(t) and (np.ptp(lo[start:i + 1]) <= 2 * tol
                           and np.ptp(hi[start:i + 1]) <= 2 * tol):
            continue
        if t[i - 1] - t[start] >= min_len:
            out.append(slice(start, i))
        start = i
    return out


@dataclass
class Response:
    amplitude: float
    delay10: float
    tau63: float
    rise10_90: float
    settle10: float
    overshoot: float


def response(t, x, t0: float, t_end: float) -> Response | None:
    xs = median3(x)
    before = (t >= t0 - 1.0) & (t < t0 - 0.05)
    after = (t >= t_end - 1.0) & (t < t_end - 0.05)
    if before.sum() < 2 or after.sum() < 2:
        return None
    base = float(np.nanmedian(xs[before]))
    final = float(np.nanmedian(xs[after]))
    amp = final - base
    if not np.isfinite(amp) or abs(amp) < 1e-6:
        return None
    win = (t >= t0) & (t < t_end)
    tw, frac = t[win], (xs[win] - base) / amp

    def first(level: float) -> float:
        hit = np.nonzero(frac >= level)[0]
        return float(tw[hit[0]] - t0) if hit.size else float("nan")

    outside = np.nonzero(np.abs(frac - 1) > 0.1)[0]
    if not outside.size:
        settle = 0.0
    elif outside[-1] + 1 < len(tw):
        settle = float(tw[outside[-1] + 1] - t0)
    else:
        settle = float("nan")  # never settled
    d10, d63, d90 = first(0.1), first(0.63), first(0.9)
    return Response(amp, d10, d63, d90 - d10, settle,
                    float(max(0.0, np.nanmax(frac) - 1)))


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("folder", type=Path)
    ap.add_argument("--step", type=float, default=2.0,
                    help="°C change of the scene's hottest/coldest within "
                    "0.5 s that counts as a step (default 2)")
    ap.add_argument("--stride", type=int, default=0,
                    help="fit the mapping models on every Nth frame "
                    "(default: about 100 frames in total)")
    args = ap.parse_args()
    rec = load(args.folder)
    out = rec.folder / "analysis"
    out.mkdir(exist_ok=True)
    lines: list[str] = []

    def say(s: str = "") -> None:
        print(s)
        lines.append(s)

    n, t = rec.n, rec.t
    if n < 3:
        print("Recording has fewer than 3 frames.", file=sys.stderr)
        return 1
    has_cam = rec.cam_y is not None
    info = rec.info
    dt = np.diff(t)
    say(f"Recording  {rec.folder.name}: {info.get('camera', '?')}, {n} frames "
        f"over {t[-1] - t[0]:.1f} s (gaps median {np.median(dt) * 1000:.0f} ms, "
        f"max {dt.max() * 1000:.0f} ms)")
    say(f"App        palette {info.get('palette')}, min span "
        f"{fmt(float(info.get('minSpan', float('nan'))), 1)} °C, settings "
        f"{json.dumps(info.get('agcParams'))}")
    if np.nanmax(rec.meta.get("shows_camera_picture", np.zeros(1))) > 0:
        say("Note       the camera picture was on screen for part of the recording")

    # ---- per-frame series ------------------------------------------------
    flat = rec.app_temp.reshape(n, -1)
    scene_lo = np.nanpercentile(flat, 0.1, axis=1)
    scene_hi = np.nanpercentile(flat, 99.9, axis=1)
    app_lo, app_hi = rec.meta["scale_low"], rec.meta["scale_high"]
    min_span = float(info.get("minSpan", 0) or 0)
    p_lo = np.nanpercentile(flat, 0.5, axis=1)
    p_hi = np.nanpercentile(flat, 99.5, axis=1)
    mid, span = (p_lo + p_hi) / 2, np.maximum(p_hi - p_lo, min_span)
    old_lo, old_hi = mid - span / 2, mid + span / 2

    cam_lo = cam_hi = np.full(n, np.nan)
    if has_cam:
        rng = np.array([camera_range(rec.cam_temp[i], rec.cam_y[i])
                        for i in range(n)])
        cam_lo, cam_hi = rng[:, 0], rng[:, 1]

    points = info.get("testPoints") or []
    series: dict[str, np.ndarray] = {}
    for p in points:
        name, x, y = p["name"], int(p["x"]), int(p["y"])
        patch = rec.app_temp[:, max(0, y - 1):y + 2, max(0, x - 1):x + 2]
        series[f"{name}_t"] = spot(rec.app_temp, x, y)
        for label, lo, hi in (("app", app_lo, app_hi), ("Old", old_lo, old_hi)):
            lv = np.nan_to_num(levels(patch, lo[:, None, None], hi[:, None, None]))
            series[f"{name}_{label}_luma"] = luma(
                rec.palette[lv.astype(int)]).reshape(n, -1).mean(1)
        if has_cam:
            series[f"{name}_camera_y"] = spot(rec.cam_y, x, y)

    # ---- camera picture and mapping ----------------------------------------
    fits: list[ModelFit] = []
    sep: list[ModelFit] = []
    if has_cam:
        uv = rec.cam_uv.mean(0)
        say("Camera     picture " + ("grey" if uv.max() < 4 else
            "COLOURED: brightness is not a clean measure, set a grey camera palette"))
        stride = args.stride or max(1, n // 100)
        fits = [f for i in range(0, n, stride)
                if (f := fit_models(rec.cam_k[i], rec.cam_y[i])) is not None]
        sep = [f for f in fits if f.separation > 0.05]
        say()
        say(f"Camera mapping: fitted on {len(fits)} frames (every {stride}th with "
            f"at least 1 °C contrast); {len(sep)} have an uneven enough spread of "
            "temperatures to tell the models apart.")
        say("  R² = share of the camera's brightness the model explains "
            "(1 = perfect), on 3x3-blurred pictures")
        use = sep or fits
        if use:
            def col(attr):
                v = np.array([getattr(f, attr) for f in use])
                return (f"median {fmt(np.median(v), 3)}, "
                        f"worst 10 % {fmt(np.percentile(v, 10), 3)}")
            say(f"  linear stretch (best clip)        {col('linear')}")
            say(f"  histogram equalisation, full      {col('full_he')}")
            say(f"  plateau equalisation (best cap)   {col('plateau_he')}")
            fixed = {p: float(np.median([f.by_plateau[p] for f in use]))
                     for p in PLATEAUS}
            best_fixed = max(fixed, key=fixed.get)
            say(f"  best single plateau for all frames: {best_fixed:g} pixels per "
                f"{HE_BIN / 64:.4f} °C step (median R² {fmt(fixed[best_fixed], 3)}); "
                "per-frame best: " + ", ".join(
                    f"{p:g} px ×{c}" for p, c in
                    Counter(f.plateau for f in use).most_common(4)))
            say("  best clip for the linear model: " + ", ".join(
                f"{q:g} % ×{c}" for q, c in
                Counter(f.clip for f in use).most_common(4)))
            lin = np.percentile([f.linear for f in use], 10)
            ple = np.percentile([f.plateau_he for f in use], 10)
            verdict = ("plateau histogram equalisation" if ple > lin + 0.01
                       else "a linear stretch" if lin > ple + 0.01
                       else "linear and plateau equalisation about equally well")
            say(f"  => judged on the hardest frames, the camera's mapping is best "
                f"described by {verdict}")
        y1, y99 = np.percentile(rec.cam_y[:, ::4, ::4], [1, 99])
        say(f"  brightness 1–99 % {y1:.0f} … {y99:.0f}; "
            f"{np.mean(rec.cam_y >= 250) * 100:.2f} % of pixels at full white, "
            f"{np.mean(rec.cam_y <= 8) * 100:.2f} % at black")
    else:
        say("Camera     no camera picture in this recording (Xtherm); app side only")

    # ---- headroom --------------------------------------------------------------
    say()
    say("Headroom (median): how far each scale reaches beyond the scene's "
        "coldest / hottest (0.1 / 99.9 %), °C; negative = the extremes are clipped")
    for label, lo, hi in (("camera", cam_lo, cam_hi), ("Old", old_lo, old_hi),
                          ("app", app_lo, app_hi)):
        if np.all(np.isnan(lo)):
            continue
        say(f"  {label:<7} low {fmt(np.nanmedian(scene_lo - lo)):>6}   "
            f"high {fmt(np.nanmedian(hi - scene_hi)):>6}")
    say(f"  Old's bar top sat {fmt(np.nanmedian(np.nanmax(flat, 1) - p_hi))} °C "
        "below the hottest pixel, so the hottest label was above the bar")

    # ---- still periods -----------------------------------------------------
    still = still_periods(t, median3(scene_lo), median3(scene_hi))
    say()
    say(f"Still periods (scene's extremes within ±0.5 °C for ≥ 1.5 s): {len(still)}")
    if still:
        say("  flicker = median frame-to-frame brightness change at the fixed "
            "spots (0–255); labels = share of frames where the printed low/high "
            "end of the colour bar (0.1 °C) changes; drift = how far the app's "
            "bar ends moved during the period (still settling from before)")
        say(f"  {'period':<15}{'camera':>8}{'Old':>7}{'app':>7}"
            f"{'Old labels':>13}{'app labels':>13}{'app drift':>11}")
        for seg in still[:8]:
            def flick(kind, seg=seg):
                v = [np.median(np.abs(np.diff(series[f"{p['name']}_{kind}"][seg])))
                     for p in points if f"{p['name']}_{kind}" in series]
                return float(np.median(v)) if v else float("nan")

            def changes(lo, hi, seg=seg):
                a = np.mean(np.diff(np.round(lo[seg], 1)) != 0)
                b = np.mean(np.diff(np.round(hi[seg], 1)) != 0)
                return f"{a * 100:3.0f}/{b * 100:3.0f} %"
            drift = max(abs(app_lo[seg][-1] - app_lo[seg][0]),
                        abs(app_hi[seg][-1] - app_hi[seg][0]))
            say(f"  {t[seg][0]:5.1f}–{t[seg][-1]:5.1f} s{fmt(flick('camera_y')):>8}"
                f"{fmt(flick('Old_luma')):>7}{fmt(flick('app_luma')):>7}"
                f"{changes(old_lo, old_hi):>13}{changes(app_lo, app_hi):>13}"
                f"{fmt(drift, 1):>8} °C")

    # ---- steps ---------------------------------------------------------------
    events = sorted([(i, "hot") for i in find_steps(t, scene_hi, args.step)]
                    + [(i, "cold") for i in find_steps(t, scene_lo, args.step)])
    usable = []
    for k, (idx, kind) in enumerate(events):
        t0 = t[idx]
        t_end = min(t[events[k + 1][0]] if k + 1 < len(events) else t[-1], t0 + 15)
        scene = scene_hi if kind == "hot" else scene_lo
        r = response(t, scene, t0, t_end)
        if t_end - t0 >= 1.5 and r is not None and abs(r.amplitude) >= args.step:
            usable.append((idx, kind, t_end, r.amplitude))
    say()
    say(f"Steps: {len(usable)} usable of {len(events)} found (scene's hottest or "
        f"coldest changing by > {args.step} °C, then ≥ 1.5 s until the next change)")
    say("  times in s after the scene changed: 10 %, 63 % (the time constant), "
        "10–90 % rise, settled within 10 %; 'over' = overshoot")
    say("  range rows: the scale end itself; spot rows: visible brightness at "
        "fixed spots whose temperature stayed put (median over those spots)")
    for k, (idx, kind, t_end, amp) in enumerate(usable):
        t0 = t[idx]
        widens = (amp > 0) == (kind == "hot")
        say()
        say(f"  Step {k + 1} at {t0:.2f} s: {kind} end {'up' if amp > 0 else 'down'} "
            f"{abs(amp):.1f} °C (the scene {'widens' if widens else 'narrows'}), "
            f"{t_end - t0:.1f} s until the next change")
        say(f"    {'series':<22}{'change':>8}{'10 %':>7}{'63 %':>7}{'10–90':>7}"
            f"{'settle':>8}{'over':>6}")
        end = 1 if kind == "hot" else 0
        cand = [("scene °C", [(scene_lo, scene_hi)[end]]),
                ("camera range °C", [(cam_lo, cam_hi)[end]]),
                ("Old scale °C", [(old_lo, old_hi)[end]]),
                ("app scale °C", [(app_lo, app_hi)[end]])]
        # Spots whose temperature stayed put (within the camera's noise and
        # a slightly moving hand): any brightness change is the gain control.
        before = (t >= t0 - 1) & (t < t0 - 0.05)
        after = (t >= t_end - 1) & (t < t_end - 0.05)
        win = (t >= t0 - 1) & (t < t_end)
        steady = []
        for p in points:
            st = median3(series[f"{p['name']}_t"])
            if (abs(np.nanmedian(st[after]) - np.nanmedian(st[before])) < 0.5
                    and np.ptp(st[win]) < 2.0):
                steady.append(p["name"])
        for label in ("camera_y", "Old_luma", "app_luma"):
            keys = [f"{nm}_{label}" for nm in steady if f"{nm}_{label}" in series]
            if keys:
                cand.append((f"spots {label.split('_')[0]} ({len(keys)})",
                             [series[k2] for k2 in keys]))
        for label, xs in cand:
            rs = [r for r in (response(t, s, t0, t_end) for s in xs) if r is not None]
            if not rs:
                say(f"    {label:<22}{'no change':>8}")
                continue
            med = {f: float(np.nanmedian([getattr(r, f) for r in rs]))
                   for f in Response.__dataclass_fields__}
            say(f"    {label:<22}{fmt(med['amplitude'], 1):>8}"
                f"{fmt(med['delay10']):>7}{fmt(med['tau63']):>7}"
                f"{fmt(med['rise10_90']):>7}{fmt(med['settle10']):>8}"
                f"{fmt(med['overshoot'] * 100, 0):>5}%")
    if not usable:
        say("  none: hold the object in view (and out of it) for a few seconds "
            "at a time, with the camera still")

    # ---- per_frame.csv ---------------------------------------------------------
    cols = {"t_s": t, "scene_low": scene_lo, "scene_high": scene_hi,
            "camera_low": cam_lo, "camera_high": cam_hi, "old_low": old_lo,
            "old_high": old_hi, "app_low": app_lo, "app_high": app_hi, **series}
    with open(out / "per_frame.csv", "w", newline="") as f:
        wr = csv.writer(f)
        wr.writerow(cols.keys())
        for i in range(n):
            wr.writerow([f"{cols[c][i]:.4f}" for c in cols])

    # ---- plots -----------------------------------------------------------------
    def mark(ax):
        for idx, _, _, _ in usable:
            ax.axvline(t[idx], color="k", lw=0.5, ls="--")
        for seg in still:
            ax.axvspan(t[seg][0], t[seg][-1], color="C1", alpha=0.08, lw=0)

    fig, ax = plt.subplots(figsize=(12, 5))
    ax.fill_between(t, scene_lo, scene_hi, color="0.88", label="scene 0.1–99.9 %")
    for label, lo, hi, style in (("camera", cam_lo, cam_hi, "-"),
                                 ("Old", old_lo, old_hi, ":"),
                                 ("app", app_lo, app_hi, "-")):
        if np.all(np.isnan(lo)):
            continue
        ax.plot(t, lo, style, color=COLOURS[label], label=label)
        ax.plot(t, hi, style, color=COLOURS[label])
    mark(ax)
    ax.set(xlabel="s", ylabel="°C",
           title="Scale ends over time (dashed lines: steps, shaded: still periods)")
    ax.legend(loc="upper right", fontsize=8)
    fig.tight_layout()
    fig.savefig(out / "ranges.png", dpi=120)
    plt.close(fig)

    if points:
        fig, axes = plt.subplots(len(points), 1, figsize=(12, 2.2 * len(points)),
                                 sharex=True)
        axes = np.atleast_1d(axes)
        for a, p in zip(axes, points):
            nm = p["name"]
            for label, key in (("camera", "camera_y"), ("Old", "Old_luma"),
                               ("app", "app_luma")):
                if f"{nm}_{key}" in series:
                    a.plot(t, series[f"{nm}_{key}"], color=COLOURS[label],
                           lw=1, label=label)
            a.set_ylim(0, 255)
            a.set_ylabel(f"{nm.upper()} ({p['x']},{p['y']})")
            b = a.twinx()
            b.plot(t, series[f"{nm}_t"], color="0.5", lw=0.7)
            b.set_ylabel("°C", color="0.5")
            mark(a)
        axes[0].legend(loc="upper right", fontsize=8, ncol=3)
        axes[-1].set_xlabel("s")
        fig.suptitle("Brightness at the fixed spots (grey: temperature)")
        fig.tight_layout()
        fig.savefig(out / "points.png", dpi=120)
        plt.close(fig)

    if has_cam:
        moments = [0]
        for idx, _, t_end, _ in usable:
            moments += [min(idx + 3, n - 1),
                        min(int(np.searchsorted(t, t_end - 0.2)), n - 1)]
        moments = sorted(set(moments + [n - 1]))[:8]
        use = sep or fits
        best_p = max(PLATEAUS[:-1], key=lambda p: np.median(
            [f.by_plateau[p] for f in use])) if use else 50
        fig, axes = plt.subplots(1, len(moments), figsize=(3.3 * len(moments), 3.6),
                                 sharey=True, squeeze=False)
        for a, i in zip(axes[0], moments):
            tt = rec.cam_temp[i].ravel()
            yy = rec.cam_y[i].ravel()
            a.scatter(tt[::7], yy[::7], s=1, c=COLOURS["camera"], alpha=0.25,
                      label="camera pixels")
            order = np.argsort(tt)
            he = equalised(rec.cam_k[i], best_p).ravel()
            coef = np.polyfit(he, blur3(rec.cam_y[i]).ravel(), 1)
            a.plot(tt[order], np.polyval(coef, he[order]), "k", lw=1,
                   label=f"plateau HE ({best_p:g} px)")
            grid = np.linspace(tt.min(), tt.max(), 200)
            for label, lo, hi in (("Old", old_lo, old_hi), ("app", app_lo, app_hi)):
                lv = levels(grid, lo[i], hi[i]).astype(int)
                a.plot(grid, luma(rec.palette[lv]), color=COLOURS[label],
                       lw=1.2, label=label)
            a.set_title(f"{t[i]:.1f} s", fontsize=9)
            a.set_xlabel("°C")
        axes[0][0].set_ylabel("brightness")
        axes[0][0].legend(fontsize=7, markerscale=6)
        fig.suptitle("Brightness against temperature: camera pixels, fitted "
                     "plateau equalisation, Old and app")
        fig.tight_layout()
        fig.savefig(out / "mapping.png", dpi=120)
        plt.close(fig)

    if usable:
        fig, axes = plt.subplots(1, len(usable), figsize=(3.8 * len(usable), 3.6),
                                 squeeze=False)
        for a, (idx, kind, t_end, amp) in zip(axes[0], usable):
            t0 = t[idx]
            win = (t >= t0 - 1) & (t < t_end)
            end = 1 if kind == "hot" else 0
            for label, x in (("scene", (scene_lo, scene_hi)[end]),
                             ("camera", (cam_lo, cam_hi)[end]),
                             ("Old", (old_lo, old_hi)[end]),
                             ("app", (app_lo, app_hi)[end])):
                xs = median3(x)
                base = np.nanmedian(xs[(t >= t0 - 1) & (t < t0 - 0.05)])
                fin = np.nanmedian(xs[(t >= t_end - 1) & (t < t_end - 0.05)])
                if np.isfinite(fin - base) and abs(fin - base) > 1e-6:
                    a.plot(t[win] - t0, (xs[win] - base) / (fin - base),
                           color=COLOURS[label], label=label)
            a.axhline(1, color="k", lw=0.5)
            a.axhline(0.63, color="k", lw=0.5, ls=":")
            a.set(title=f"{kind} {'up' if amp > 0 else 'down'} at {t0:.1f} s",
                  xlabel="s after step", ylim=(-0.3, 1.5))
        axes[0][0].legend(fontsize=8)
        axes[0][0].set_ylabel("share of the change")
        fig.tight_layout()
        fig.savefig(out / "steps.png", dpi=120)
        plt.close(fig)

    (out / "summary.txt").write_text("\n".join(lines) + "\n")
    print(f"\nWrote {out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
