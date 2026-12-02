# /// script
# requires-python = ">=3.11"
# dependencies = ["numpy>=1.26", "matplotlib>=3.8"]
# ///
"""Width of the hot mug's edge (10-90 %) and the frequency content of the scene against noise: how far the optics blur.

Run from anywhere with uv: uv run research/tools/optics_edge.py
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
np.set_printoptions(precision=2, suppress=True, linewidth=200)
r = load(DATA/"raw_20261201_095341")
# mug present ~8.5-22s; take frames 100..170, mean (still scene) to beat noise
T = (r.cam_k[100:170]/64.0).mean(0)
gx = np.abs(np.diff(T,axis=1))
y,x = np.unravel_index(np.argmax(gx), gx.shape)
print("strongest horizontal edge at", y, x, "step %.2f°C"%gx[y,x])
for yy in (y-2, y, y+2):
    print(" row", yy, T[yy, x-6:x+8])
# 10-90 width averaged over several rows along the edge
widths=[]
for yy in range(y-6,y+7):
    p = T[yy, x-8:x+9]; lo,hi=p[:3].mean(), p[-3:].mean()
    if abs(hi-lo)<2: continue
    q=(p-lo)/(hi-lo)
    if hi<lo: q=1-q; q=(p-hi)/(lo-hi); q=1-q if False else (p-hi)/(lo-hi)
    q = (p-min(lo,hi))/abs(hi-lo) if hi>lo else (max(lo,hi)-p)/abs(hi-lo)
    xs=np.arange(len(q)); 
    try:
        x10=np.interp(0.1,q,xs); x90=np.interp(0.9,q,xs); widths.append(x90-x10)
    except Exception: pass
print("10-90 %% edge width (px): median %.2f over %d rows"%(np.median(widths), len(widths)))
# radial PSD: scene frame mean vs single-frame noise
def psd1d(a):
    a = a - a.mean(); F=np.abs(np.fft.rfft(a,axis=1))**2
    return F.mean(0)
f = np.fft.rfftfreq(256)
single = r.cam_k[100]/64.0
noise = single - T
Ps = psd1d(T); Pn = psd1d(noise)
for fr in (0.05,0.1,0.15,0.2,0.25,0.3,0.35,0.4,0.45,0.5):
    k=np.argmin(abs(f-fr)); print(f" f={fr:.2f} cyc/px  scene(mean) {Ps[k]:9.3f}  single-frame noise {Pn[k]:7.3f}")
