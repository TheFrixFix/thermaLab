# /// script
# requires-python = ">=3.11"
# dependencies = ["numpy>=1.26", "matplotlib>=3.8"]
# ///
"""Draw four scenes with the app's mapping (linear, 5 C minimum span) side by side for each filter. Needs the pattern from pattern_holdout.py.

Run from anywhere with uv: uv run research/tools/filter_pictures.py
Reads the raw recordings in testing_data/; see research/70-noise-and-shutter.md.
"""
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
DATA = ROOT / "testing_data"
OUT = DATA / "noise_analysis"  # pictures and the sensor pattern; ignored by git
sys.path[:0] = [str(ROOT / "tools"), str(HERE)]
import numpy as np
from agc_analysis import load
import matplotlib.pyplot as plt
from noise_filters import binomial, sigma_filter, Temporal
from agc_compare import box3_extremes, linear_min_span
out=OUT; out.mkdir(parents=True, exist_ok=True)
P = np.load(out/"fpn_pattern.npy")  # from all periods; for display only
q = lambda a: np.round(a/0.05)*0.05   # the app's 0.05 °C counts
def view(t, lo, hi): return linear_min_span(t, lo-0.3, hi+0.3, 5.0)
scenes = [("raw_20261201_105430", 20.0, (40,150,60,200), "handprint on a wall"),
          ("raw_20261201_111235", None, (0,192,0,256), "plain wall, small ice cube far away"),
          ("raw_20261201_095341", 15.0, (100,192,40,180), "hot mug: edges"),
          ("raw_20261201_111556", None, (0,192,0,256), "plain wall, small lighter flame")]
for name, at, (y0,y1,x0,x1), what in scenes:
    r=load(DATA/name)
    if at is None:
        T=r.cam_k/64.0-273.15
        i = int(np.argmin(T.reshape(r.n,-1).min(1))) if "ice" in what else int(np.argmax(T.reshape(r.n,-1).max(1)))
    else:
        i=int(np.argmin(abs(r.t-at)))
    # temporal filter run over the preceding 3 s (8 fps here, so it does less than at 25 fps)
    F=Temporal(0.1,0.08,0.2); j0=int(np.searchsorted(r.t, r.t[i]-3))
    for j in range(j0,i+1):
        yT=F(q(r.cam_k[j]/64.0-273.15), r.t[j]-r.t[j-1] if j>j0 else 0)
    x=q(r.cam_k[i]/64.0-273.15)
    lo,hi=box3_extremes(x)
    panels=[("camera's own picture", r.cam_y[i]),
            ("app now (no filter)", view(x,lo,hi)),
            ("plain 3x3 blur (what to avoid)", view(q(binomial(x)),lo,hi)),
            ("3x3 sigma filter, 0.15 °C", view(q(sigma_filter(x,0.15)),lo,hi)),
            ("sensor pattern removed", view(q(x-P),lo,hi)),
            ("pattern removed + sigma 0.15", view(q(sigma_filter(x-P,0.15)),lo,hi)),
            ("pattern + sigma + gated temporal", view(q(sigma_filter(yT-P,0.15)),lo,hi)),
            ("pattern + sigma, not re-rounded", view(sigma_filter(x-P,0.15),lo,hi))]
    fig,axes=plt.subplots(2,4,figsize=(18,(y1-y0)/(x1-x0)*9+1.2))
    for ax,(t,img) in zip(axes.ravel(),panels):
        ax.imshow(img[y0:y1,x0:x1],cmap="gray",vmin=0,vmax=255,interpolation="nearest"); ax.set_title(t,fontsize=10); ax.axis("off")
    fig.suptitle(f"{what} — {name} at {r.t[i]:.1f} s, scene {lo:.2f}…{hi:.2f} °C, app mapping (linear, 5 °C min span)")
    fig.tight_layout(); fn=out/f"filter_pictures_{name[-6:]}.png"; fig.savefig(fn,dpi=100); plt.close(fig); print(fn)
