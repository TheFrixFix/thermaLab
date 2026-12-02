# /// script
# requires-python = ">=3.11"
# dependencies = ["numpy>=1.26", "matplotlib>=3.8"]
# ///
"""Score the spatial filter candidates: grain and flicker on plain walls, pattern against persistent structure removed (split by shutter clicks), edge sharpness on the mug, ice cube and flame extremes.

Run from anywhere with uv: uv run research/tools/filter_scores.py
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
from noise_filters import *
S = 0.028  # temporal noise per frame, °C
cands = {
  "sigma 0.15 + speckle rule (cap 0.4)": lambda a: sigma_kc(a, 0.15),
  "sigma 0.12 + speckle rule (cap 0.4)": lambda a: sigma_kc(a, 0.12),
  "sigma 0.20 + speckle rule (cap 0.4)": lambda a: sigma_kc(a, 0.20),
  "binomial 3x3 (plain blur)": binomial,
  "median 3x3": median3,
  "sigma 3x3, thr 0.10": lambda a: sigma_filter(a, 0.10),
  "sigma 3x3, thr 0.15": lambda a: sigma_filter(a, 0.15),
  "sigma 3x3, thr 0.15, 60% blend": lambda a: sigma_filter(a, 0.15, 0.6),
  "sigma 3x3 binomial-wt, thr 0.15": lambda a: sigma_filter(a, 0.15, 1.0, W121),
  "bilateral 3x3, sr 0.08": lambda a: bilateral(a, 0.08),
}
def hpstd(a):
    return (a - binomial(binomial(a))).std()
out=[]
# 1) flat wall, FFC split. segments (before, after) in still wall recordings
segs = {"raw_20261201_105430": [((440,500),(520,580)), ((950,1008),(1025,1085))], "raw_20261201_111235": [((20,74),(90,150))]}
recs = {k: load(DATA/k) for k in list(segs)+["raw_20261201_095341","raw_20261201_111556"]}
def frames(r, a, b):
    keep=[a]+[i for i in range(a+1,b) if (r.cam_k[i]!=r.cam_k[i-1]).any()]
    return [r.cam_k[i]/64.0 - 273.15 for i in keep]
print(f"{'filter':36s} | flat wall: grain  flicker  pattern-removed  detail-removed | edges kept | ice cube Δ  flame Δ")
def evaluate(name, F):
    gr=[]; fl=[]; pat=[]; det=[]
    for k, pairs in segs.items():
        r=recs[k]
        for (a,b),(c,d) in pairs:
            fb=frames(r,a,b); fa=frames(r,c,d)
            Rb=np.mean([x-F(x) for x in fb],0); Ra=np.mean([x-F(x) for x in fa],0)
            Rb-=Rb.mean(); Ra-=Ra.mean()
            shared=max(0,(Rb*Ra).mean()); tot=((Rb**2).mean()+(Ra**2).mean())/2
            det.append(np.sqrt(shared)); pat.append(np.sqrt(max(0,tot-shared)))
            ys=[F(x) for x in fb[:20]]
            gr.append(np.mean([hpstd(y) for y in ys]))
            fl.append(np.median([np.std(ys[i+1]-ys[i])/np.sqrt(2) for i in range(len(ys)-1)]))
    # edges: mug frames, gradient at strongest 1% edges of the temporal mean
    r=recs["raw_20261201_095341"]; fm=frames(r,100,170)
    M=np.mean(fm,0); g=np.hypot(*np.gradient(M)); mask=g>np.percentile(g,99)
    gk=[]
    for x in fm[::5]:
        y=F(x); gk.append(np.hypot(*np.gradient(y))[mask].mean()/np.hypot(*np.gradient(x))[mask].mean())
    # small objects: ice cube min (111235 cube in view ~ frames?), flame max (111556)
    r=recs["raw_20261201_111235"]; T=r.cam_k/64.0-273.15
    mins=T.reshape(r.n,-1).min(1); cube=np.argsort(mins)[:30]
    dc=np.mean([F(T[i]).min()-T[i].min() for i in cube])
    r=recs["raw_20261201_111556"]; T=r.cam_k/64.0-273.15
    maxs=T.reshape(r.n,-1).max(1); fl_i=np.argsort(maxs)[-30:]
    df=np.mean([F(T[i]).max()-T[i].max() for i in fl_i])
    print(f"{name:36s} | {np.mean(gr):.4f}   {np.mean(fl):.4f}    {np.mean(pat):.4f}          {np.mean(det):.4f}       |  {np.mean(gk):.2f}      | {dc:+.2f}      {df:+.2f}")
evaluate("none", lambda a: a)
for n,F in cands.items(): evaluate(n,F)
