# /// script
# requires-python = ">=3.11"
# dependencies = ["numpy>=1.26", "matplotlib>=3.8"]
# ///
"""Average the pixel pattern per period between shutter clicks, test its subtraction on each recording left out, and save the pattern from all periods for the picture scripts.

Run from anywhere with uv: uv run research/tools/pattern_holdout.py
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
def res(a): return a - sigma_filter(a, 0.3)   # edge-safe residual
names = ["raw_20261201_003605","raw_20261201_095341","raw_20261201_105430","raw_20261201_111235","raw_20261201_111556","raw_20261201_112322"]
periods = {}  # name -> list of (mean residual, frames)
for nm in names:
    r = load(DATA/nm); n = r.n
    same = np.r_[False, (np.diff(r.cam_k.reshape(n,-1),axis=0)==0).all(1)]
    # FFC = run of >=2 identical frames; cut there
    cuts=[0]
    i=0
    while i<n:
        if same[i] and i+1<n and same[i+1]:
            j=i
            while j<n and (same[j] or (j+1<n and same[j+1])): j+=1
            cuts.append(j+3); i=j+3
        else: i+=1
    cuts.append(n)
    ps=[]
    for a,b in zip(cuts[:-1],cuts[1:]):
        idx=[k for k in range(a,b) if not same[k]]
        if len(idx)<40: continue
        ps.append((np.mean([res(r.cam_k[k]/64.0) for k in idx],0), (a,b)))
    periods[nm]=ps
    print(nm, "periods:", [p[1] for p in ps])
allp=[(nm,p) for nm in names for p in periods[nm]]
M=np.array([p[0] for _,p in allp])
C=np.corrcoef(M[:,4:-4,4:-4].reshape(len(M),-1))
off=C[~np.eye(len(M),dtype=bool)]
print(f"{len(M)} periods; corr between period patterns: mean {off.mean():.2f} (min {off.min():.2f}, max {off.max():.2f})")
A_all=M.mean(0); OUT.mkdir(parents=True, exist_ok=True); np.save(OUT/"fpn_pattern.npy", A_all)
print(f"pattern from all periods: std {A_all.std():.4f}")
for nm in names:
    others=[p[0] for (n2,p) in allp if n2!=nm]
    A=np.mean(others,0)
    r=load(DATA/nm)
    idx=range(0,r.n,3)
    g0=np.mean([hp(r.cam_k[k]/64.0).std() for k in idx]); g1=np.mean([hp(r.cam_k[k]/64.0 - A).std() for k in idx])
    s0=np.mean([hp(sigma_filter(r.cam_k[k]/64.0,0.15)).std() for k in idx]); s1=np.mean([hp(sigma_filter(r.cam_k[k]/64.0-A,0.15)).std() for k in idx])
    print(f" {nm} (pattern from {len(others)} other periods): grain {g0:.4f} → {g1:.4f} ({100*(1-g1/g0):.0f} % less);  with sigma 0.15: {s0:.4f} → {s1:.4f}")
