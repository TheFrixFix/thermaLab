# /// script
# requires-python = ">=3.11"
# dependencies = ["numpy>=1.26", "matplotlib>=3.8"]
# ///
"""Simulate frames of the closed shutter reaching the display AGC (the untested Xtherm V1 case): how far the bar shrinks and how long it takes to recover.

Run from anywhere with uv: uv run research/tools/shutter_frames_sim.py
Reads the raw recordings in testing_data/; see research/70-noise-and-shutter.md.
"""
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
DATA = ROOT / "testing_data"
OUT = DATA / "noise_analysis"  # pictures and the sensor pattern; ignored by git
sys.path[:0] = [str(ROOT / "tools"), str(HERE)]
import numpy as np, math
from agc_analysis import load
from agc_compare import box3_extremes
from agc_sim import Agc, OneEuro, P
rng=np.random.default_rng(0)
for name, at in [("raw_20261201_095341", 15.0), ("raw_20261201_105430", 60.0)]:
    r=load(DATA/name); T=r.cam_k/64.0-273.15
    c=int(np.argmin(abs(r.t-at))); k0=c-60
    shutter_temp = float(np.median(T[c])) + 3.0   # shutter a little warmer than the room
    for closed in (0.5, 1.0):
        agc=Agc(); rmax=OneEuro(); rows=[]
        for k in range(k0, c+60):
            dt=r.t[k]-r.t[k-1] if k>k0 else 0
            f = T[k]
            if r.t[c] <= r.t[k] < r.t[c]+closed:
                f = shutter_temp + rng.normal(0,0.03,f.shape)
            lo,hi=box3_extremes(f); L,H=agc.update(lo,hi,dt,P)
            rows.append((r.t[k]-r.t[c], L, H, rmax.update(hi,dt,P)))
        R=np.array(rows); pre=R[R[:,0]<0][-1]; post=R[R[:,0]>=0]
        back=post[(post[:,0]>closed)&(np.abs(post[:,1]-pre[1])<0.3)&(np.abs(post[:,2]-pre[2])<0.3)]
        print(f"{name} scene bar {pre[1]:.1f}…{pre[2]:.1f}, shutter {shutter_temp:.1f} °C closed {closed}s: "
              f"bar goes to {post[:,1].max():.1f}…{post[:,2].min():.1f}, max readout {pre[3]:.1f} → {post[:,3].min():.1f}, "
              f"bar back within 0.3 °C {back[0,0]-closed if len(back) else float('nan'):.2f} s after opening")
