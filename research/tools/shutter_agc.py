# /// script
# requires-python = ">=3.11"
# dependencies = ["numpy>=1.26", "matplotlib>=3.8"]
# ///
"""Replay the chosen display AGC and readout filter across every shutter click: the temperature step after a click and how the bar and readouts move.

Run from anywhere with uv: uv run research/tools/shutter_agc.py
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
from agc_compare import box3_extremes
from agc_sim import Agc, OneEuro, P

ev={"raw_20261201_095341":33,"raw_20261201_105430":[507,1014],"raw_20261201_111235":80,"raw_20261201_111556":432,"raw_20261201_112322":267}
for name, cs in ev.items():
    r=load(DATA/name); cs = cs if isinstance(cs,list) else [cs]
    T=r.cam_k/64.0-273.15
    for c in cs:
        # freeze run
        same=lambda i: (r.cam_k[i]==r.cam_k[i-1]).all()
        a=c
        while same(a) or same(a-1): a-=1
        b=c
        while same(b) or same(b+1) or same(b+2): b+=1
        # global offset: median per-pixel change, before (a-6..a-1) vs after windows
        base=np.median(T[a-8:a-1],0)
        print(f"== {name}: frozen frames {a}..{b} ({r.t[b]-r.t[a-1]:.2f} s); median pixel change vs before:")
        print("   " + "  ".join(f"{r.t[k]-r.t[b]:+.2f}s:{np.median(T[k]-base):+.3f}" for k in list(range(b, min(r.n,b+6)))+[min(r.n-1,b+10), min(r.n-1,b+20)]))
        # replay AGC & readouts from 10 s before to 5 s after (scene-limited)
        agc=Agc(); rmax=OneEuro(); rmin=OneEuro(); rc=OneEuro()
        k0=int(np.searchsorted(r.t, r.t[a]-10)); k1=min(r.n, b+40)
        rows=[]
        for k in range(k0,k1):
            dt=r.t[k]-r.t[k-1] if k>k0 else 0
            lo,hi=box3_extremes(T[k]); L,H=agc.update(lo,hi,dt,P)
            cen=T[k][95:98,127:130].mean()
            rows.append((k, r.t[k], lo, hi, L, H, rmin.update(lo,dt,P), rmax.update(hi,dt,P), rc.update(cen,dt,P)))
        R=np.array(rows)
        pre=R[(R[:,0]>=a-8)&(R[:,0]<a)]; post=R[(R[:,0]>b)&(R[:,0]<=b+25)]
        print(f"   bar before {pre[-1,4]:.2f}…{pre[-1,5]:.2f}; after: low moves {post[:,4].min()-pre[-1,4]:+.2f}/{post[:,4].max()-pre[-1,4]:+.2f}, high {post[:,5].min()-pre[-1,5]:+.2f}/{post[:,5].max()-pre[-1,5]:+.2f} within 3 s")
        print(f"   readouts: max {pre[-1,7]:.2f} → range {post[:,7].min():.2f}…{post[:,7].max():.2f};  min {pre[-1,6]:.2f} → {post[:,6].min():.2f}…{post[:,6].max():.2f};  centre {pre[-1,8]:.2f} → {post[:,8].min():.2f}…{post[:,8].max():.2f}")
