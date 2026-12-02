# /// script
# requires-python = ">=3.11"
# dependencies = ["numpy>=1.26", "matplotlib>=3.8"]
# ///
"""Write 30 plain-wall frames as the app's 0.05 C counts (little-endian
uint16, 256x192 each) for filter_bench.dart.

Run from anywhere with uv: uv run research/tools/filter_bench_frames.py
"""
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
DATA = ROOT / "testing_data"
OUT = DATA / "noise_analysis"
sys.path[:0] = [str(ROOT / "tools"), str(HERE)]
import numpy as np
from agc_analysis import load

r = load(DATA / "raw_20261201_105430")
frames = [np.round((r.cam_k[i] / 64.0 - 273.15 + 40) * 20).astype("<u2") for i in range(1030, 1060)]
OUT.mkdir(parents=True, exist_ok=True)
np.array(frames).tofile(OUT / "frames.u16")
print(OUT / "frames.u16")
