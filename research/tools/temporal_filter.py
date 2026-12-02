# /// script
# requires-python = ">=3.11"
# dependencies = ["numpy>=1.26", "matplotlib>=3.8"]
# ///
"""Gated filter over time on the 25 fps handheld recording: flicker, lag and ghosting. Also checks whether noise over time is white.

Run from anywhere with uv: uv run research/tools/temporal_filter.py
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
from noise_filters import Temporal, binomial
# whiteness: successive frame differences of a still wall should correlate at -0.5
r = load(DATA/"raw_20261201_111235")
idx=[i for i in range(100,170) if (r.cam_k[i]!=r.cam_k[i-1]).any()]
T=np.array([r.cam_k[i]/64.0 for i in idx]); D=np.diff(T,axis=0); D-=D.mean(axis=(1,2),keepdims=True)
print(f"still wall @8fps: corr(D_t, D_t+1) = {np.mean([np.corrcoef(D[i].ravel(),D[i+1].ravel())[0,1] for i in range(len(D)-1)]):.3f} (white noise: -0.50)")
h = load(DATA/"raw_20261201_003605")
X=[h.cam_k[i]/64.0 for i in range(h.n)]; t=h.t
# motion per frame: mean |x_t - x_{t-1}|
mot=np.r_[0,[np.abs(X[i]-X[i-1]).mean() for i in range(1,h.n)]]
still=mot<np.percentile(mot,15); fast=mot>np.percentile(mot,85)
print(f"handheld @25fps: motion per frame median {np.median(mot):.3f} °C; still frames <{np.percentile(mot,15):.3f}, fast >{np.percentile(mot,85):.3f}")
print(f"{'temporal filter':34s} flicker(still) flicker(all)  lag |y-x| all  fast  p99.9(fast)  pixels lag>0.2 (fast)")
for name,(tau,g1,g2) in {"none":(1e-9,1,2),"tau 0.06 gate 0.08-0.20":(0.06,0.08,0.20),"tau 0.10 gate 0.08-0.20":(0.10,0.08,0.20),"tau 0.10 gate 0.10-0.30":(0.10,0.10,0.30),"tau 0.20 gate 0.08-0.20":(0.20,0.08,0.20),"tau 0.10 no gate":(0.10,1e3,2e3)}.items():
    F=Temporal(tau,g1,g2); Y=[]
    for i in range(h.n):
        Y.append(F(X[i], t[i]-t[i-1] if i else 0).copy())
    Y=np.array(Y); Xa=np.array(X)
    dY=np.r_[[0],[np.std(Y[i]-Y[i-1]-(Y[i]-Y[i-1]).mean()) for i in range(1,h.n)]]
    lag=np.abs(Y-Xa).reshape(h.n,-1)
    print(f"{name:34s} {np.median(dY[still])/np.sqrt(2):.4f}        {np.median(dY[1:])/np.sqrt(2):.4f}      {lag.mean():.4f}      {lag[fast].mean():.4f}  {np.percentile(lag[fast],99.9):.3f}      {(lag[fast]>0.2).mean()*100:.3f} %")
