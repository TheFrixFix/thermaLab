# /// script
# requires-python = ">=3.11"
# dependencies = ["numpy>=1.26", "matplotlib>=3.8"]
# ///
"""Fit a 7x7 linear kernel from the camera's temperatures to its own picture on plain walls: how much the camera smooths, and whether it filters over time.

Run from anywhere with uv: uv run research/tools/camera_kernel.py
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
np.set_printoptions(precision=3, suppress=True, linewidth=160)
R=3
def shifts(a, R):
    h,w=a.shape; p=np.pad(a,R,mode='edge')
    return np.stack([p[R+dy:R+dy+h,R+dx:R+dx+w] for dy in range(-R,R+1) for dx in range(-R,R+1)],-1)
def box(a, r=1):
    p = np.pad(a, r, mode='edge'); k=2*r+1
    return sum(p[r+dy:r+dy+a.shape[-2], r+dx:r+dx+a.shape[-1]] for dy in range(-r,r+1) for dx in range(-r,r+1))/k/k
for name, frames in {"raw_20261201_111235": list(range(100,170,3)), "raw_20261201_105430": list(range(1030,1190,8)), "raw_20261201_095341": list(range(10,30,2))+list(range(100,120,2))}.items():
    r = load(DATA/name)
    X=[];Yv=[]
    for i in frames:
        T = r.cam_k[i]/64.0; Y = r.cam_y[i]
        S = shifts(T,R)[R:-R,R:-R].reshape(-1,(2*R+1)**2)
        yy = Y[R:-R,R:-R].ravel()
        # restrict to unsaturated
        m = (yy>3)&(yy<252)
        X.append(S[m]); Yv.append(yy[m])
    X=np.concatenate(X); Yv=np.concatenate(Yv)
    # fit per-frame offsets? use global + intercept; scene narrow so linear gain ok
    A=np.c_[X, np.ones(len(X))]
    w,*_=np.linalg.lstsq(A,Yv,rcond=None)
    k=w[:-1].reshape(2*R+1,2*R+1); g=k.sum()
    pred=A@w; r2=1-((Yv-pred)**2).mean()/Yv.var()
    print("==",name,f"gain {g:.1f} levels/°C  R²={r2:.3f}")
    print(" kernel / gain:"); print(k/g)
    kn=k/g
    print(f" white-noise gain of kernel sqrt(sum k²) = {np.sqrt((kn**2).sum()):.2f}  (1 = untouched, <1 smooths)")
    # frequency response along x
    for f in (0.1,0.25,0.5):
        H = np.sum(kn*np.cos(2*np.pi*f*np.arange(-R,R+1))[None,:])
        print(f"  response at {f} cycles/px (horizontal): {H:.2f}")
    # FPN in Y: correlation of hp(mean Y) vs hp(mean T)
    Tm = (r.cam_k[frames]/64.0).mean(0); Ym=r.cam_y[frames].mean(0)
    a=(Tm-box(Tm)).ravel(); b=(Ym-box(Ym)).ravel()
    print(f" corr hp(mean T) vs hp(mean Y): {np.corrcoef(a,b)[0,1]:.2f}")
    # temporal noise of Y vs T in still frames, consecutive non-identical
    ids = frames
    dT = np.diff(r.cam_k[ids]/64.0,axis=0); dY=np.diff(r.cam_y[ids],axis=0)
    dT -= dT.mean(axis=(1,2),keepdims=True); dY-=dY.mean(axis=(1,2),keepdims=True)
    sT=np.median(dT.reshape(len(dT),-1).std(1))/np.sqrt(2); sY=np.median(dY.reshape(len(dY),-1).std(1))/np.sqrt(2)
    print(f" temporal noise T {sT:.4f} °C ×gain = {sT*g:.2f} levels; with kernel {sT*g*np.sqrt((kn**2).sum()):.2f}; measured Y {sY:.2f} levels")
