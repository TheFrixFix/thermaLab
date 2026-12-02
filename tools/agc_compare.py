# /// script
# requires-python = ">=3.11"
# dependencies = ["numpy>=1.26", "matplotlib>=3.8"]
# ///
"""Side-by-side pictures of display AGC mappings on a raw recording.

Usage: uv run tools/agc_compare.py <recording folder> [--at 5,15,40]

For a few moments of the recording, draws the camera's own picture next to
the same frame mapped by several candidate methods from the app's recorded
temperatures, plus their brightness-against-temperature curves. Each picture
is the steady state for that one frame (no smoothing over time), so it shows
how the methods look, not how they move. Without --at it picks a typical plain
moment, the one with the hottest object and the one with the coldest.
Writes <folder>/analysis/compare_<time>s.png.
"""

import argparse
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import agc_analysis as A  # noqa: E402

import matplotlib.pyplot as plt  # noqa: E402  (backend set by agc_analysis)

BIN = 0.0625  # °C per histogram step, as the camera's 1/16 K resolution


def box3_extremes(t: np.ndarray) -> tuple[float, float]:
    b = A.blur3(np.nan_to_num(t, nan=float(np.nanmean(t))))
    return float(b.min()), float(b.max())


def linear(t, lo, hi):
    return np.clip((t - lo) / max(hi - lo, 1e-3), 0, 1) * 255


def linear_min_span(t, lo, hi, span, below=0.2):
    """Linear, widened to at least `span` °C. The extra room goes `below`
    under the scene and the rest above it, so a narrow scene sits low in
    the range, as the camera draws it."""
    if hi - lo < span:
        lo -= below * (span - (hi - lo))
        hi = lo + span
    return linear(t, lo, hi)


def knee(t, lo, hi, q_lo, q_hi, span, tail=0.1, below=0.2):
    """Linear on the 1–99 % range (widened to `span` like linear_min_span)
    over the middle of the range, with the outliers out to the extremes
    squeezed into the bottom and top `tail` of it. When nothing lies beyond
    the middle part's own slope, the tails just continue it, so the
    picture equals the plain linear scale; small hot or cold objects then
    keep their detail instead of clipping, and the bar still reaches them."""
    if q_hi - q_lo < span:
        q_lo -= below * (span - (q_hi - q_lo))
        q_hi = q_lo + span
    ext = tail / (1 - 2 * tail) * (q_hi - q_lo)  # tail width at the middle's slope
    a = min(lo, q_lo - ext)
    b = max(hi, q_hi + ext)
    xs = [a, q_lo, q_hi, b]
    ys = [0, tail * 255, (1 - tail) * 255, 255]
    return np.interp(t, xs, ys)


def plateau(t, cap):
    """Plateau histogram equalisation, 0..255. cap=None is full equalisation."""
    v = np.nan_to_num(t, nan=float(np.nanmean(t)))
    lo = v.min()
    b = ((v - lo) / BIN).astype(int)
    h = np.bincount(b.ravel()).astype(np.float64)
    if cap is not None:
        h = np.minimum(h, cap)
    cdf = np.cumsum(h)
    cdf = (cdf - cdf[0]) / max(cdf[-1] - cdf[0], 1)
    return cdf[b] * 255


def capped_plateau(t, cap, gain=37.0, below=0.2, top=250.0):
    """Plateau equalisation whose total brightness range is limited to
    `gain` levels per °C of the scene's span, placed like linear_min_span:
    the closest model found of the camera's own mapping."""
    v = np.nan_to_num(t, nan=float(np.nanmean(t)))
    lo, hi = box3_extremes(v)
    rng = min(top, gain * (hi - lo))
    return below * (top - rng) + rng * plateau(v, cap) / 255


def sharpen(img, amount=1.5):
    """Unsharp mask: boosts edges about 2 px wide, like the camera's own
    detail enhancement."""
    base = A.blur3(A.blur3(img))
    return np.clip(img + amount * (img - base), 0, 255)


def methods(t):
    lo, hi = box3_extremes(t)
    p_lo, p_hi = np.nanpercentile(t, [0.5, 99.5])
    q_lo, q_hi = np.nanpercentile(t, [1, 99])
    cand = linear_min_span(t, q_lo, q_hi, 6.5)
    capped = capped_plateau(t, 20)
    return [
        ("Old: linear, 0.5–99.5 % clip", linear(t, p_lo, p_hi)),
        ("Linear, extremes ±0.3 °C", linear(t, lo - 0.3, hi + 0.3)),
        ("Linear 1–99 %, min span 6.5 °C, low", cand),
        ("Linear, extremes, min span 6.5 °C, low", linear_min_span(t, lo, hi, 6.5)),
        ("Knee: 1–99 % linear, outliers in end 10 %",
         knee(t, lo, hi, q_lo, q_hi, 6.5)),
        ("Plateau equalisation, 50 px", plateau(t, 50)),
        ("Capped plateau 20 px, 37 levels/°C", capped),
        ("Full histogram equalisation", plateau(t, None)),
        ("Linear 1–99 %, min span, + sharpening", sharpen(cand)),
        ("Capped plateau + sharpening", sharpen(capped)),
    ]


def pick_moments(rec) -> list[float]:
    t = rec.app_temp
    idx = range(0, rec.n, 3)
    lo = np.array([np.nanpercentile(t[i], 0.1) for i in idx])
    hi = np.array([np.nanpercentile(t[i], 99.9) for i in idx])
    times = rec.t[list(idx)]
    spread = hi - lo
    # A typical plain moment rather than the very narrowest frame, which is
    # often a single odd frame while something enters the view.
    plain = np.argmin(np.abs(spread - np.percentile(spread, 25)))
    picks = [times[plain], times[np.argmax(hi)], times[np.argmin(lo)]]
    out = []
    for p in picks:
        if all(abs(p - q) > 1 for q in out):
            out.append(float(p))
    return out


def draw(rec, i: int, out: Path) -> None:
    t = rec.app_temp[i]
    cam = rec.cam_y[i] if rec.cam_y is not None else None
    ms = methods(t)
    panels = ([("Camera's own picture", cam)] if cam is not None else []) + ms
    fig, axes = plt.subplots(3, 4, figsize=(17, 9.2))
    axes = axes.ravel()
    for ax, (name, img) in zip(axes, panels):
        ax.imshow(img, cmap="gray", vmin=0, vmax=255, interpolation="nearest")
        ax.set_title(name, fontsize=9)
        ax.axis("off")

    # Brightness against temperature for each method.
    ax = axes[-1]
    v = t.ravel()
    ok = np.isfinite(v)
    rng = np.random.default_rng(0)
    sel = rng.choice(np.flatnonzero(ok), size=min(4000, ok.sum()), replace=False)
    order = sel[np.argsort(v[sel])]
    if cam is not None:
        ax.scatter(v[sel], cam.ravel()[sel], s=1, c="C3", alpha=0.3,
                   label="camera")
    for k, (name, img) in enumerate(ms):
        if "sharpening" in name:
            continue  # same curve as its unsharpened version
        ax.plot(v[order], img.ravel()[order], lw=1, color=f"C{[2, 0, 9, 1, 8, 5, 7, 6][k]}",
                label=name.split(":")[0] if ":" in name else name[:30])
    ax.set_xlabel("°C")
    ax.set_ylabel("brightness")
    ax.set_ylim(-5, 260)
    ax.legend(fontsize=6, loc="lower right")
    ax.set_title("Brightness against temperature", fontsize=9)
    for ax in axes[len(panels):-1]:
        ax.axis("off")

    lo, hi = np.nanpercentile(t, [0.1, 99.9])
    fig.suptitle(f"{rec.folder.name} at {rec.t[i]:.1f} s: scene {lo:.1f} … {hi:.1f} °C "
                 "(single frame, no smoothing over time)")
    fig.tight_layout()
    fig.savefig(out, dpi=110)
    plt.close(fig)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("folder", type=Path)
    ap.add_argument("--at", help="comma-separated times in s")
    args = ap.parse_args()
    rec = A.load(args.folder)
    times = [float(x) for x in args.at.split(",")] if args.at else pick_moments(rec)
    out_dir = args.folder / "analysis"
    out_dir.mkdir(exist_ok=True)
    for s in times:
        i = int(np.argmin(np.abs(rec.t - s)))
        out = out_dir / f"compare_{rec.t[i]:05.1f}s.png"
        draw(rec, i, out)
        print(out)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
