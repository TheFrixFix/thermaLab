# Display AGC: research branch

Branch `research/display-agc`. AGC (automatic gain control) is how a thermal
image's colour mapping adapts to the scene. This branch works on the app's
own version of it: how the automatic colour scale follows the scene, and
how the temperature readings on screen (hottest, coldest, centre, points)
are calmed so they stop jumping around. The aim is behaviour that feels
like the camera's built-in gain control. Only the display changes; the
measured temperatures do not.

Everything is tuned live from a temporary panel. Once good values are
found, they become the defaults and the panel is removed.

Open the panel with the **sliders button** at the top right of the main
screen; it works only while the camera streams. The image stays visible
above the panel and every change applies at once. Settings are remembered
across restarts, except "Show the camera's own picture".

## Controls

### Presets

| Preset | What it does |
|---|---|
| Old | Behaviour before this branch: scale from the 0.5 %/99.5 % temperatures of each frame, no smoothing, single-pixel labels |
| Default | The new defaults listed below |
| Slow AGC | Lazier scale: widens in 1.5 s, narrows in 6 s, ignores changes under 0.5 °C |
| Snap out | Scale jumps outwards at once when a reading leaves it, narrows in 4 s, 12 % headroom |
| EMA only | Plain smoothing (time constant 1 s) for scale and readouts, no deadband |

### Live numbers (read only)

- **Scale**: the colour bar's current low … high.
- **Readout**: the coldest and hottest values shown on screen.
- **Camera dark/bright**: average temperature of the darkest and brightest
  1 % of pixels in the camera's own picture, roughly the bottom and top of
  the camera's scale. Tiny1-C cameras only.
- **Camera linear fit**: the camera's range estimated by fitting picture
  brightness against temperature. R² near 1 means the camera's mapping is
  close to linear and the fit can be trusted. Works best with a grey camera
  palette.
- **Camera brightness**: mean picture brightness and its 1–99 % spread
  (0–255).

### Comparison and recording

- **Show the camera's own picture**: replaces the app's image with the
  picture the camera colours itself, using its built-in gain control.
  Tiny1-C cameras only.
- **Record step test / Stop and share**: records one CSV row per frame and
  opens the share sheet when stopped. The file also stays on the phone in
  the app's external files folder under `agc`.

### Scale target: what the bar aims at

| Control | Meaning | Default |
|---|---|---|
| percentile / extremes | Aim at percentiles of all pixels, or at the hottest and coldest readings (keeps the labels inside the bar) | extremes |
| Low / High percentile | Cut-offs for "percentile" mode | 0.5 % / 99.5 % |
| pixel / box3 | Hottest/coldest as a single pixel (noisy) or the most extreme 3×3 average (same as point readings) | box3 |
| Headroom, share of span | Extra room beyond the readings on each side, as a share of their spread | 8 % |
| Headroom, fixed | Extra room in °C on each side, added on top | 0.3 °C |
| Minimum span | The bar is never narrower than this. This is the app's normal setting, also used outside the panel | (unchanged) |

### Scale motion: how the bar's ends move

| Control | Meaning | Default |
|---|---|---|
| none / ema / spring | Jump every frame; plain smoothing (fast start, slow finish); or a spring that eases in and out without overshoot | spring |
| Time constant outwards | Response time while an end widens | 0.5 s |
| Time constant inwards | Response time while an end narrows | 3 s |
| Deadband | An end stays put until its target is this far away | 0.3 °C |
| Jump out when a reading leaves the scale | Widen instantly instead of gliding when something leaves the bar | off |

### Readouts: hottest, coldest, centre and measurement points

| Control | Meaning | Default |
|---|---|---|
| none / ema / oneEuro | Raw values; smoothing with a fixed delay; or a one-euro filter that is calm while steady and fast once the value really moves | oneEuro |
| Time constant | Response time for ema | 0.5 s |
| Cutoff while steady | How calm oneEuro is when nothing changes; lower is calmer but slower | 0.4 Hz |
| Speed response (beta) | How much oneEuro speeds up on real changes; higher means less lag but more jitter | 0.3 |

## How to test

**Before and after.** Point the camera at a still scene and switch between
the *Old* and *Default* presets. Watch the numbers on the colour bar and the
hottest/coldest labels. With *Default*, the labels should stay inside the
bar, and the bar's numbers should change slowly or not at all.

**Readout noise.** Aim at an evenly warm wall and watch the centre reading.
Lower *Cutoff while steady* until the value stops flickering, then raise
*beta* until a hand passing in front still shows up quickly.

**Responsiveness.** Bring a hot object (a mug of hot water, a hand) into the
view and take it away again:

- The bar should widen within about a second and must not leave the hot
  spot off the scale for long. If it does, shorten *Time constant outwards*,
  add headroom or turn on *Jump out*.
- After the object leaves, the bar should narrow gently. If narrowing is too
  slow or too fast, adjust *Time constant inwards*.
- If the bar keeps moving slightly on a still scene, raise the *Deadband*.

**Against the camera's own gain control (Tiny1-C).**

1. Turn on *Show the camera's own picture* and repeat the hot-object test.
   This shows how quickly and smoothly the camera adapts by itself. Switch
   back and compare the feel.
2. Record a step test: aim at a wall, start recording, wait about 10 s, hold
   a hot object in view for about 10 s, remove it, wait about 15 s, stop.
3. In the CSV, plot over time `scale_low` and `scale_high` (the app's bar)
   against `t_at_dark` and `t_at_bright` (the camera's range). Compare how
   long each takes to rise and to settle. Also plot `read_max` against
   `raw_max` to see how much the readout filter calms the hottest reading
   and how much delay it adds.
4. Record one test per preset or setting change, so the files can be
   compared side by side. Each file's first line holds the parameters it
   was recorded with.

**Things to look out for:** the bar lagging behind fast scenes (panning
across a room), small hot spots appearing at the edge of the bar, and a
scene that has stopped changing but keeps "breathing" in colour.

## Where the code is

- `lib/probe/display_agc.dart`: the scale target, its motion and the
  readout filters. This part stays.
- `lib/probe/agc_lab.dart`, `lib/probe/native_agc.dart`,
  `lib/app/agc_panel.dart`: the temporary panel, the comparison with
  the camera's own picture and the recorder. These go away once the
  defaults are settled.
