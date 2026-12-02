# /// script
# requires-python = ">=3.11"
# dependencies = ["numpy>=1.26", "matplotlib>=3.8"]
# ///
"""Subtract a sensor pattern averaged over two moving recordings only (few shutter periods): helps little, because each period has its own pattern.

Run from anywhere with uv: uv run research/tools/pattern_single.py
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
from noise_filters import binomial, sigma_filter
def hp(a): return a - binomial(binomial(a))
def moving(r, a, b):
    return [r.cam_k[i]/64.0 for i in range(a,b) if i==a or (r.cam_k[i]!=r.cam_k[i-1]).any()]
pan = load(DATA/"raw_20261201_112322"); hh = load(DATA/"raw_20261201_003605")
train = moving(pan,0,376) + moving(hh,0,666)
P = np.mean([hp(x) for x in train],0)
# Use the 3x3 sigma-filtered hp so edges in the training scenes don't leak in
P2 = np.mean([x - sigma_filter(x, 0.15) for x in train],0)
print(f"pattern from {len(train)} moving frames: std {P.std():.4f} °C; largest |P| {np.abs(P).max():.3f} at {np.unravel_index(np.abs(P).argmax(), P.shape)}; pixels |P|>0.2: {(np.abs(P)>0.2).sum()}")
# Correction map: P is a hp version of the pattern; also try a pattern from raw residual (x - box5)
for name, segs in {"raw_20261201_105430": [(440,500),(520,580),(1030,1100)], "raw_20261201_111235": [(20,74),(90,150)], "raw_20261201_111556": [(100,200)], "raw_20261201_095341": [(0,30),(100,170)]}.items():
    r = load(DATA/name)
    for a,b in segs:
        fr = moving(r,a,b)
        g0 = np.mean([hp(x).std() for x in fr]); g1 = np.mean([hp(x-P).std() for x in fr])
        g2 = np.mean([hp(sigma_filter(x-P,0.15)).std() for x in fr])
        mean0 = hp(np.mean(fr,0)).std(); mean1 = hp(np.mean(fr,0)-P).std()
        print(f"{name} {a}-{b}: single-frame grain {g0:.4f} → minus pattern {g1:.4f} ({100*(1-g1/g0):.0f} % less) → +sigma0.15 {g2:.4f};  static grain {mean0:.4f} → {mean1:.4f}")
