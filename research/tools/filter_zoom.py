# /// script
# requires-python = ">=3.11"
# dependencies = ["numpy>=1.26", "matplotlib>=3.8"]
# ///
"""Zoomed crop of a plain wall at five times the contrast: grain of the camera, the app and the sigma filter, rounded to 0.05 C or kept at full precision. Needs the pattern from pattern_holdout.py.

Run from anywhere with uv: uv run research/tools/filter_zoom.py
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
from noise_filters import *
from agc_compare import box3_extremes, linear_min_span
out=OUT; out.mkdir(parents=True, exist_ok=True); P=np.load(out/"fpn_pattern.npy")
q=lambda a: np.round(a/0.05)*0.05
def hp(a): return a-binomial(binomial(a))
r=load(DATA/"raw_20261201_105430"); i=int(np.argmin(abs(r.t-130)))
x=q(r.cam_k[i]/64.0-273.15); lo,hi=box3_extremes(x)
view=lambda t: linear_min_span(t, lo-0.3, hi+0.3, 5.0)
ys,xs=slice(60,124),slice(150,246)
c=[("camera's own picture",r.cam_y[i].astype(float)),("app now",view(x)),
   ("sigma 0.15 + outlier rule, kept at 0.05 °C",view(q(sigma_kc(x,0.15)))),
   ("sigma 0.15 + outlier rule, full precision",view(sigma_kc(x,0.15))),
   ("pattern + sigma 0.15 + outlier, 0.05 °C",view(q(sigma_kc(x-P,0.15)))),
   ("pattern + sigma 0.15 + outlier, full precision",view(sigma_kc(x-P,0.15)))]
fig,ax=plt.subplots(2,3,figsize=(15,7.2))
for a,(t,img) in zip(ax.ravel(),c):
    crop=img[ys,xs]; m=crop.mean()
    a.imshow(crop,cmap="gray",vmin=m-25,vmax=m+25,interpolation="nearest"); a.axis("off")
    a.set_title(f"{t}: grain {hp(img)[ys,xs].std():.2f}",fontsize=10)
fig.suptitle("Plain wall crop, contrast ×5. Grain in grey levels at a 5 °C span")
fig.tight_layout(); fig.savefig(out/"filter_zoom.png",dpi=95)
