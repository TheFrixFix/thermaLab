# /// script
# requires-python = ">=3.11"
# dependencies = ["numpy>=1.26", "matplotlib>=3.8"]
# ///
"""Per-frame numbers around each shutter click: temperatures, pixel-scale grain, the camera picture's brightness and the app's recorded scale.

Run from anywhere with uv: uv run research/tools/shutter_detail.py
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
ev = {"raw_20261201_095341":[33], "raw_20261201_105430":[507,1014], "raw_20261201_111235":[80], "raw_20261201_111556":[432], "raw_20261201_112322":[267]}
for name, idxs in ev.items():
    r = load(DATA/name)
    T = r.cam_temp; Y = r.cam_y; n=r.n
    m = r.meta
    # flat region estimate: high-pass std (pixel minus 3x3 mean) -> spatial noise
    def hp(a):
        p = np.pad(a,1,mode='edge'); s = sum(p[1+dy:1+dy+a.shape[0],1+dx:1+dx+a.shape[1]] for dy in(-1,0,1) for dx in (-1,0,1))/9
        return a - s
    for c in idxs:
        print(f"== {name} event ~{c}")
        print(" i     t     Tmean  Tmin   Tmax   hpT   dT_prev  Ymean  Y1%  Y99%  hpY   app_lo app_hi  readmax")
        for i in range(c-4, min(n, c+14)):
            t = T[i]; y = Y[i]
            dTp = np.abs(T[i]-T[i-1]).mean()
            print(f"{i:4d} {r.t[i]:6.2f} {t.mean():6.2f} {t.min():6.2f} {t.max():6.2f} {np.std(hp(t)):.3f} {dTp:7.3f}  {y.mean():5.1f} {np.percentile(y,1):5.1f} {np.percentile(y,99):5.1f} {np.std(hp(y)):.2f}  {m['scale_low'][i]:6.2f} {m['scale_high'][i]:6.2f} {m['read_max'][i]:6.2f}")
