# /// script
# requires-python = ">=3.11"
# dependencies = ["numpy>=1.26", "matplotlib>=3.8"]
# ///
"""Find the camera's shutter clicks in every recording: runs of identical frames, jumps of the mean temperature, the noisiest frames.

Run from anywhere with uv: uv run research/tools/shutter_scan.py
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
for folder in sorted(DATA.glob("raw_*")):
    r = load(folder)
    T = r.cam_temp; Y = r.cam_y; A = r.app_temp
    n = r.n
    sp = np.nanstd(T.reshape(n,-1),1)
    mean = np.nanmean(T.reshape(n,-1),1)
    dT = np.r_[np.nan, np.abs(np.diff(T.reshape(n,-1),axis=0)).mean(1)]
    dY = np.r_[np.nan, np.abs(np.diff(Y.reshape(n,-1),axis=0)).mean(1)]
    ident = np.r_[False, (np.diff(r.cam_k.reshape(n,-1),axis=0)==0).all(1)]
    identY = np.r_[False, (np.diff(Y.reshape(n,-1),axis=0)==0).all(1)]
    dt = np.diff(r.t)
    print(folder.name, "n", n, "dur %.1f"%(r.t[-1]-r.t[0]), "dt median %.3f max %.3f"%(np.median(dt), dt.max()))
    print("  identical T frames:", np.flatnonzero(ident)[:20], " identical Y:", np.flatnonzero(identY)[:20])
    # uniform frames
    print("  min spatial std %.3f at %d (median %.3f)"%(sp.min(), sp.argmin(), np.median(sp)))
    # jumps in mean
    dm = np.r_[0, np.diff(mean)]
    big = np.flatnonzero(np.abs(dm) > 0.15)
    print("  mean jumps >0.15C:", [(int(i), round(float(r.t[i]),2), round(float(dm[i]),2)) for i in big][:15])
    k = np.argsort(dT[1:])[-5:]+1
    print("  top mean|dT| frames:", [(int(i), round(float(r.t[i]),2), round(float(dT[i]),3)) for i in k])
