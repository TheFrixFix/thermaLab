# /// script
# requires-python = ">=3.11"
# dependencies = ["numpy>=1.26", "matplotlib>=3.8"]
# ///
"""Split the noise of still walls: noise over time (from frame differences), its spatial correlation, column and row noise, and how much of the pixel pattern a shutter click changes.

Run from anywhere with uv: uv run research/tools/noise_split.py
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
np.set_printoptions(precision=3, suppress=True, linewidth=150)
def box(a, r=1):
    p = np.pad(a, r, mode='edge'); k=2*r+1
    return sum(p[r+dy:r+dy+a.shape[-2], r+dx:r+dx+a.shape[-1]] for dy in range(-r,r+1) for dx in range(-r,r+1))/k/k
def corr(x, dy, dx):
    h, w = x.shape[-2:]
    a1 = x[..., max(0,dy):h+min(0,dy), max(0,dx):w+min(0,dx)]
    a2 = x[..., max(0,-dy):h+min(0,-dy), max(0,-dx):w+min(0,-dx)]
    return (a1*a2).mean()/np.sqrt((a1*a1).mean()*(a2*a2).mean())
for name, ffcs in {"raw_20261201_105430": [507,1014], "raw_20261201_111235": [80], "raw_20261201_111556":[432]}.items():
    r = load(DATA/name)
    T = r.cam_k.astype(np.float64)/64
    n = r.n
    keep = np.r_[True, np.abs(np.diff(r.cam_k.reshape(n,-1),axis=0)).sum(1) > 0]
    idx = np.flatnonzero(keep)
    D = T[idx[1:]] - T[idx[:-1]]
    D = D - D.mean(axis=(1,2), keepdims=True)
    # robust: per-frame std of diff, take median (scene changes inflate some)
    s = np.median(D.reshape(len(D),-1).std(1))/np.sqrt(2)
    print("==", name)
    print(f" temporal white noise per pixel (frame-diff/√2): {s:.4f} °C  (quantisation step 0.0625, q/√12={0.0625/np.sqrt(12):.4f})")
    sel = D.reshape(len(D),-1).std(1) < 1.2*np.median(D.reshape(len(D),-1).std(1))
    Ds = D[sel]
    print(" spatial corr of temporal noise (from frame diffs):")
    print(np.array([[corr(Ds, dy, dx) for dx in range(-2,3)] for dy in range(-2,3)]))
    # temporal noise in column/row means
    print(f" per-frame column-mean noise {Ds.mean(1).std()/np.sqrt(2):.4f}, row-mean noise {Ds.mean(2).std()/np.sqrt(2):.4f}; white would be {s/np.sqrt(192):.4f}/{s/np.sqrt(256):.4f}")
    # FPN change across FFC
    for c in ffcs:
        bef = T[c-14:c-4].mean(0); aft = T[c+8:c+18].mean(0)
        dd = (aft - box(aft,2)) - (bef - box(bef,2))
        print(f" FFC@{c}: hp(after)-hp(before) std {dd.std():.4f} °C  (averaging noise contributes ~{s*np.sqrt(2/10):.4f}); corr(0,1) {corr(dd,0,1):.2f} corr(1,0) {corr(dd,1,0):.2f}")
        print(f"   hp std before {(bef-box(bef,2)).std():.4f} after {(aft-box(aft,2)).std():.4f};  column-structure change std {(dd.mean(0)).std():.4f} row {(dd.mean(1)).std():.4f}")
