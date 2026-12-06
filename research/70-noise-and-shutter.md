# Display AGC: noise filtering and the shutter

Two questions, answered from the six P2 Pro recordings in [40-camera-agc.md](40-camera-agc.md):

- What light noise filter makes the picture better without much computation and without softening it?
- What happens to the display AGC when the camera's shutter clicks?

All numbers come from the camera's own temperatures (the lower half of the Tiny1-C frame), one camera unit, one day, mostly at about 8 fps.

## Where the noise comes from

The camera sends temperatures in steps of 1/16 K (0.0625 °C), although the format allows 1/64 K. The app stores them as counts of 0.05 °C, so its steps are slightly uneven.

On a plain wall a single frame has about 0.065 °C of pixel-scale grain (pixel minus a 5×5 smoothed copy). At the 5 °C minimum span that is about 3 grey levels, clearly visible. It splits into four parts:

| Part | Size | How it was measured |
|---|---|---|
| Noise over time | 0.028 °C per frame and pixel | Differences between consecutive frames of a still scene, which cancel everything static. Neighbouring pixels correlate only weakly (0.1), so it is close to independent per pixel |
| Pattern that changes at each shutter click | about 0.037 °C | High-pass image averaged before and after a click on a still wall: the difference is 0.064 °C, although the wall did not change |
| Permanent sensor pattern | about 0.037 °C | High-pass images averaged over 11 periods between clicks in all six recordings (walls, mug, pan, a handheld take 11 hours earlier) correlate at 0.46–0.54 with each other, whatever the scene |
| Real texture of the wall at pixel scale | negligible | The pattern that survives from scene to scene accounts for what the clicks do not change |

The optics do not resolve single pixels: the 10–90 % width of the hot mug's edge is about 5 pixels. So anything a 3×3 filter removes on a plain surface is noise, not detail.

The camera's own picture still carries the per-pixel pattern of its temperatures (correlation 0.9 between the two), but damps pixel-scale detail strongly: a linear fit from temperature to brightness on plain walls keeps 25–33 % of the centre pixel and spreads the rest over a 5×5 area. On the mug the fit fails because the camera's mapping is not linear there. No filtering over time showed in the camera's picture, but at about 8 fps a short one would not show.

On the plain wall the camera's picture has 0.61 grey levels of grain at its own gain of about 30–40 levels per °C, about 0.017 °C.

## Filter candidates

Tested offline on the camera's temperatures, rounded to the app's 0.05 °C counts like in the app.

| Filter | Grain on a plain wall (°C) | Edge sharpness kept (mug) | Small objects (ice cube, flame peak) |
|---|---|---|---|
| None | 0.065 | 1.00 | unchanged |
| Plain 3×3 blur (1-2-1) | 0.015 | 0.84 | ice cube +3.4 °C, flame −14 °C |
| 3×3 median | 0.023 | 1.00 | ice cube +5.0 °C, flame −20 °C |
| 3×3 bilateral, range 0.08 °C | 0.046 | 1.00 | unchanged |
| 3×3 sigma filter, 0.15 °C | 0.033 | 1.00 | unchanged, but leaves single speckles |
| **3×3 sigma filter, 0.15 °C, with a speckle rule** | **0.029** | **0.99** | **unchanged** |
| Same with 0.12 °C / 0.20 °C | 0.039 / 0.019 | 0.99 | unchanged |

Edge sharpness is the mean gradient at the strongest 1 % of the mug's edges, filtered against unfiltered.

- **Sigma filter:** each pixel becomes the mean of itself and those of its 8 neighbours within 0.15 °C of it, about 2.3 times the pixel's noise. On a plain surface it averages; across an edge or a small hot spot the other side is beyond the threshold and is left out, so edges and peaks keep their values.
- **Speckle rule:** a pixel whose deviation lies beyond the threshold from almost all its neighbours is not averaged at all and stays as a lone speckle. With fewer than 3 similar pixels (itself included), it takes the median of its 8 neighbours. Only if it lies within 0.4 °C of that median, though: without that limit the rule took the flame's peak pixel for a speckle and cut 21 °C off it, because on a steep peak every neighbour is far away.
- **Output precision:** with the noise gone, the app's 0.05 °C counts show as flat patches on gentle gradients, about 2.6 grey levels apart at a 5 °C span. The filter's output has to keep finer steps (for example quarter counts) up to the colouring; rounded back to 0.05 °C the grain measure rises from 1.14 to 1.31 levels and the patches show.
- **Plain blur and median** remove more grain but soften edges and destroy small hot and cold objects. The bilateral filter is gentler than the sigma filter for more computation.

In the app the filter belongs on the picture only. Measured temperatures, the hottest and coldest readings, the colour bar's ends and the readouts stay on the unfiltered temperatures. The filter never leaves the range of a pixel's neighbourhood, so the filtered picture never runs beyond the bar.

The 0.15 °C threshold fits this P2 Pro. Other cameras, the Xtherm ones above all, have different noise, so the threshold should follow a noise estimate per camera (for example the median absolute pixel-to-neighbourhood difference on a part of the frame) rather than a fixed value.

### Removing the permanent sensor pattern

The permanent pattern can be measured once per camera and subtracted, which costs one subtraction per pixel and smooths nothing. Averaged over the other recordings' periods between clicks and tested on the left-out one:

| Recording | Grain | Pattern removed | Sigma filter | Pattern removed + sigma filter |
|---|---|---|---|---|
| Handprint wall (105430) | 0.064 | 0.054 (−15 %) | 0.032 | 0.023 |
| Ice cube wall (111235) | 0.066 | 0.056 (−16 %) | 0.035 | 0.025 |
| Flame wall (111556) | 0.071 | 0.061 (−13 %) | 0.040 | 0.032 |

With the pattern removed and the filter output kept at full precision, the wall has about 0.016 °C of grain, about what the camera's own picture shows.

The pattern has to be averaged over many periods between clicks: within one period the pattern of that period does not average away, so a single recording's average helped only 5 %. Building it needs a calibration step per camera (moving the camera around over several shutter clicks, or learning it slowly in the background while the camera moves) and a check that it holds over days and at other camera temperatures. It is a second step after the sigma filter.

### Filtering over time

A per-pixel recursive filter, gated by the size of the change: a change under 0.08 °C is smoothed with a 0.1 s time constant, a change over 0.2 °C passes at once, softly in between. The time constant is in seconds, so the filter also catches up by itself after a gap in the frames.

- **No ghosting:** on the handheld recording at 25 fps no pixel lagged more than 0.06 °C (99.9th percentile during fast movement), by construction it cannot lag more than the upper gate. The same filter without the gate smeared by up to 26 °C.
- **Benefit unknown:** noise over time (0.028 °C) is the smaller part of the grain, and the sigma filter already lowers the flicker from 0.028 to 0.021 °C. No recording holds still at 25 fps, so how much the gated filter adds on a still scene is not measured. Low priority until it is.

### Cost

A Dart version on a real 256×192 frame, compiled ahead of time and run on a Mac:

| Step | Time per frame |
|---|---|
| Hottest and coldest 3×3 search (already in the app, for comparison) | 0.24 ms |
| Subtracting the sensor pattern | 0.06 ms |
| Sigma filter with the speckle rule | 1.1 ms |
| Gated filter over time | 0.5 ms |
| All three | 1.7 ms |

A frame lasts 40 ms at 25 fps. A phone is maybe 3–5 times slower, still a small share, and the loops are not optimised yet (no fast path for inner pixels).

## The shutter

### Tiny1-C (P2 Pro): the camera's own calibration

The P2 Pro calibrates on its own; the recordings hold six clicks, and the one recording long enough for two shows them 61 s apart. Each time:

- **The picture freezes for 0.5–0.7 s.** The camera repeats its last frame; the temperatures start moving again about 0.25 s before the camera's own picture.
- **Then the temperatures step** by −0.06 to −0.19 °C on still scenes (+0.12 to +0.19 °C once, on a scene that was drifting anyway) and settle back within about 1 s. The first frame after a click is a little noisier, and the pixel pattern changes (see above).
- **The camera's own picture jumps** in brightness at once: its gain control re-adapts within a frame of the new calibration.

The app's display AGC with the chosen settings (0.3 s grow, 0.9 s shrink, 0.3 °C deadband and headroom, 5 °C minimum span), replayed across every click:

- During the freeze the app gets identical frames, so nothing moves.
- The step after it is smaller than the deadband: on all still-scene clicks the bar did not move. It moved only where the scene itself changed (the flame coming into view, the pan).
- The readouts (hottest, coldest, centre) shift by 0.1–0.2 °C, softened by the one-euro filter the app used then.

So the app rides through the camera's own calibration better than the camera's picture does. What is missing: the "Shutter…" badge shows only for clicks from the Shutter button, not for the camera's own; repeated identical frames would detect the freeze. For the noise filters a click changes nothing important: the sigma filter works on each frame alone, the permanent pattern survives clicks, and the gated filter over time absorbs the small step.

### Xtherm V2: the app's own correction

The app hides frames while it holds the shutter closed and for 0.8 s after. The first frame after that reaches the AGC with the time step capped at 0.5 s, so the bar moves about 80 % of the way when growing and 40 % when shrinking if the scene changed meanwhile. No problem.

### Xtherm V1: not covered

On V1 cameras the app only clicks the shutter (after connecting and from the Shutter button) and does not hide any frames. Whether V1 firmware freezes the picture during the click, like the P2 Pro, or sends frames of the closed shutter is not known; no Xtherm recording exists.

If it sends shutter frames, the AGC sees a uniform scene. Simulated with 0.5 s of uniform frames at a shutter 3 °C above the room's median, on the mug scene:

- The bar shrinks from 20.6–51.5 °C to 22.4–40.6 °C, so the mug turns white.
- The hottest reading drops from 51.0 to 25.6 °C.
- The bar is back within 0.3 °C of where it was about 1.3 s after the shutter opens.

A likely fix, cheap and certain for clicks the app makes itself: hide frames for about 1 s after a V1 click, as for V2. If V1 cameras also click on their own, a frame whose spread suddenly collapses would have to be detected as well. An Xtherm V1 recording through a click would show whether either is needed.

## Scripts

Everything above comes from the scripts in research/tools. Each is a uv script that runs from any folder (`uv run research/tools/<name>.py`), reads the recordings in testing_data and reuses the loader of tools/agc_analysis.py. Pictures, the sensor pattern and the benchmark's frames go into testing_data/noise_analysis, which git ignores.

| Script | Answers |
|---|---|
| noise_filters.py | The candidate filters (blur, median, sigma with and without the speckle rule, bilateral, gated over time); used by the others |
| agc_sim.py | The app's display AGC and readout filter in Python, with the defaults at the time of these findings (0.3 s grow, 20 % below, one-euro readouts); the app has moved on since, see [75-phone-test.md](75-phone-test.md) |
| noise_split.py | Noise over time, its spatial correlation, and how much of the pixel pattern a shutter click changes |
| pattern_correlation.py | The permanent sensor pattern: correlation of the pixel pattern across scenes and recordings |
| pattern_single.py | Why a pattern from one or two recordings hardly helps |
| pattern_holdout.py | Pattern subtraction tested on each recording left out; saves the pattern for the picture scripts, so run it first |
| camera_kernel.py | How the camera smooths its own picture |
| optics_edge.py | How far the optics blur (the mug's edge) |
| filter_scores.py | The table of filter candidates |
| temporal_filter.py | The gated filter over time: lag, ghosting, flicker |
| filter_pictures.py, filter_zoom.py | Side-by-side pictures of the filters, and the zoomed plain wall |
| filter_bench_frames.py, filter_bench.dart | The cost table; the comment at the top of the Dart file says how to compile and run it |
| shutter_scan.py, shutter_detail.py | Where the shutter clicks are and what each frame around them looks like |
| shutter_agc.py | The display AGC and readouts replayed across every click |
| shutter_frames_sim.py | Frames of the closed shutter reaching the AGC (the Xtherm V1 case) |
