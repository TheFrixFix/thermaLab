# /// script
# requires-python = ">=3.11"
# dependencies = ["numpy>=1.26", "matplotlib>=3.8"]
# ///
"""Correlate the averaged pixel-scale pattern between scenes and recordings: a permanent sensor pattern shows as correlation whatever the scene.

Run from anywhere with uv: uv run research/tools/pattern_correlation.py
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
from noise_filters import binomial
def hp(a): return a - binomial(binomial(a))
def pat(name, a, b):
    r = load(DATA/name)
    return np.mean([hp(r.cam_k[i]/64.0) for i in range(a,b)],0)
P = {
 "pan 0-260 (moving)": pat("raw_20261201_112322", 0, 260),
 "pan 275-376 (moving, after FFC)": pat("raw_20261201_112322", 275, 376),
 "handheld 003605 (25fps)": pat("raw_20261201_003605", 0, 600),
 "wall 105430 440-500": pat("raw_20261201_105430", 440, 500),
 "wall 105430 520-580": pat("raw_20261201_105430", 520, 580),
 "wall 111235 20-74": pat("raw_20261201_111235", 20, 74),
 "wall 111235 90-150": pat("raw_20261201_111235", 90, 150),
 "mug scene 095341 0-30": pat("raw_20261201_095341", 0, 30),
}
names=list(P); print("std:", {k: round(float(P[k].std()),4) for k in names})
def c(a,b):
    a=a[4:-4,4:-4]; b=b[4:-4,4:-4]; return np.corrcoef(a.ravel(),b.ravel())[0,1]
print(" "*34 + " ".join(f"{i:6d}" for i in range(len(names))))
for i,a in enumerate(names):
    print(f"{i} {a:32s}" + " ".join(f"{c(P[a],P[b]):6.2f}" for b in names))
