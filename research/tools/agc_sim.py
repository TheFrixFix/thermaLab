"""The app's display AGC (DisplayAgc) and one-euro readout filter (Readout) in Python, for replaying recordings. Keep in step with lib/probe/display_agc.dart."""
import math

import numpy as np

class End:
    def __init__(s, out): s.out=out; s.v=None; s.moving=False
    def step(s, tgt, dt, p):
        if s.v is None or dt<=0: s.v=tgt; return
        if not s.moving:
            if abs(tgt-s.v)<=p['deadband']: return
            s.moving=True
        grow=(tgt-s.v)*s.out>0; tau=max(1e-3, p['tauGrow'] if grow else p['tauShrink'])
        s.v += (tgt-s.v)*(1-math.exp(-dt/tau))
        if abs(tgt-s.v) < max(0.02, p['deadband']*0.1): s.moving=False
class Agc:
    def __init__(s): s.lo=End(-1); s.hi=End(1)
    def update(s, tl, th, dt, p, minSpan=5.0):
        lo=tl-p['headroom']; hi=th+p['headroom']
        if hi-lo<minSpan: lo-=p['spanBelow']*(minSpan-(hi-lo)); hi=lo+minSpan
        s.lo.step(lo,dt,p); s.hi.step(hi,dt,p); return s.lo.v, s.hi.v
class OneEuro:
    def __init__(s): s.v=None; s.d=0
    def update(s, x, dt, p):
        if s.v is None or dt<=0: s.v=x; s.d=0; return x
        a=lambda fc: 1/(1+1/(2*math.pi*max(1e-3,fc))/dt)
        s.d += ((x-s.v)/dt - s.d)*a(1.0)
        s.v += (x-s.v)*a(p['minCutoff']+p['beta']*abs(s.d)); return s.v

# The chosen defaults (AgcParams in lib/probe/display_agc.dart).
P = dict(headroom=0.3, spanBelow=0.2, tauGrow=0.3, tauShrink=0.9, deadband=0.3, minCutoff=0.4, beta=0.3)
