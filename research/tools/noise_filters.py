"""Candidate display noise filters on temperature frames (°C, float)."""
import numpy as np

def nb(a):
    """(9, h, w) stack of the 3x3 neighbourhood, edges clamped. Index 4 = centre."""
    p = np.pad(a, 1, mode='edge'); h, w = a.shape
    return np.stack([p[1+dy:1+dy+h, 1+dx:1+dx+w] for dy in (-1,0,1) for dx in (-1,0,1)])

W121 = np.array([1,2,1,2,4,2,1,2,1], float)[:, None, None]

def binomial(a, sigma=None):
    return (nb(a)*W121).sum(0)/16

def median3(a, sigma=None):
    return np.median(nb(a), 0)

def sigma_filter(a, thr, blend=1.0, weights=None):
    """Mean of the 3x3 neighbours within thr of the centre (Lee's sigma filter).
    blend < 1 keeps part of the centre pixel."""
    n = nb(a); c = n[4]
    m = (np.abs(n - c) <= thr).astype(float)
    if weights is not None: m = m*weights
    out = (n*m).sum(0)/m.sum(0)
    return c + blend*(out - c)

def bilateral(a, sr, blend=1.0):
    n = nb(a); c = n[4]
    w = W121*np.exp(-0.5*((n-c)/sr)**2)
    out = (n*w).sum(0)/w.sum(0)
    return c + blend*(out-c)

class Temporal:
    """Per-pixel recursive filter gated by the change: a change under g1 is
    smoothed with time constant tau, over g2 passes at once, soft in between."""
    def __init__(self, tau, g1, g2):
        self.tau, self.g1, self.g2 = tau, g1, g2; self.y = None
    def __call__(self, x, dt):
        if self.y is None or dt <= 0:
            self.y = x.copy(); return self.y
        a = 1 - np.exp(-dt/self.tau)
        d = x - self.y
        k = a + (1-a)*np.clip((np.abs(d)-self.g1)/(self.g2-self.g1), 0, 1)
        self.y = self.y + k*d
        return self.y

def sigma_k(a, thr, kmin=3):
    """Sigma filter; a pixel with fewer than kmin similar pixels (itself
    included) is an outlier and takes the median of its 8 neighbours."""
    n = nb(a); c = n[4]
    m = (np.abs(n - c) <= thr)
    cnt = m.sum(0)
    out = (n*m).sum(0)/cnt
    med = np.median(np.delete(n, 4, axis=0), 0)
    return np.where(cnt < kmin, med, out)

def sigma_kc(a, thr, kmin=3, cap=0.4):
    """sigma_k, but only pixels within cap of their neighbours' median count
    as speckles; real peaks (steeper than that) stay untouched."""
    n = nb(a); c = n[4]
    m = (np.abs(n - c) <= thr)
    cnt = m.sum(0)
    out = (n*m).sum(0)/cnt
    med = np.median(np.delete(n, 4, axis=0), 0)
    return np.where((cnt < kmin) & (np.abs(c-med) < cap), med, out)
