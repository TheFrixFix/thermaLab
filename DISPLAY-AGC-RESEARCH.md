# Display AGC: research branch

Branch `research/display-agc`. AGC (automatic gain control) is how a thermal image's colour mapping adapts to the scene. This branch works on the app's own version of it: how the automatic colour scale follows the scene, and how the temperature readings on screen (hottest, coldest, centre, points) are calmed so they stop jumping around. The aim is behaviour that feels like the camera's built-in gain control. Only the display changes; the measured temperatures do not.

Everything is tuned live from a temporary panel. Once good values are found, they become the defaults and the panel is removed.

Open the panel with the **sliders button** at the top right of the main screen; it works only while the camera streams. The image stays visible above the panel and every change applies at once. Settings are remembered across restarts, except "Show the camera's own picture".

## Controls

The panel holds only the parameters of the chosen method (see *Conclusion*): a linear colour scale from the coldest to the hottest reading, a minimum span placed low, exponential smoothing and the one-euro readout filter. **Reset to defaults** sets all of them, including the minimum span, back to the defaults below.

### Live numbers (read only)

- **Scale**: the colour bar's current low … high.
- **Readout**: the coldest and hottest values shown on screen.
- **Camera dark/bright**: average temperature of the darkest and brightest 1% of pixels in the camera's own picture, roughly the bottom and top of the camera's scale. Tiny1-C cameras only.
- **Camera linear fit**: the camera's range estimated by fitting picture brightness against temperature. R² near 1 means the camera's mapping is close to linear and the fit can be trusted. Works best with a grey camera palette.
- **Camera brightness**: mean picture brightness and its 1–99 % spread (0–255).

### Comparison and recording

- **Show the camera's own picture**: replaces the app's image with the picture the camera colours itself, using its built-in gain control. Tiny1-C cameras only.
- **Record step test / Stop and share**: records one CSV row per frame and opens the share sheet when stopped. The file also stays on the phone in the app's external files folder under `agc`.
- **Record point test / Stop and share**: records one CSV row per frame with both pictures sampled at seven spots: the fixed spots M (middle) and A–D (a quarter of the way in from each corner), plus the hottest and coldest marker where the app shows them. For each spot it records position, temperature, the camera picture's brightness, the spot's level on the app's colour bar (0 bottom … 255 top) and the brightness of the colour the app draws. Each value is a 3×3 average. Saved and shared like the step test, with file names starting `points_`.
- **Show test points**: draws M and A–D on the image so you can aim the camera before recording. They are always shown while any recording runs, together with a red REC badge at the top of the main screen that names the running recordings and their time. Recordings keep running when the panel is closed; reopen it to stop them.
- **Record raw frames / Stop raw recording**, with **5 fps / 10 fps / all**: saves complete frames (the camera's picture and its own temperatures exactly as received, plus the app's temperatures, scale and markers) for offline analysis. Each frame is about 300 KB, so 40 s at 5 fps is about 60 MB; "all" keeps every frame. When it stops, a dialog shows the folder on the phone and the adb command to copy it. All three recorders can run at the same time.

### Scale: what the bar spans

The bar is linear and ends at the hottest and coldest 3×3 average.

| Control | Meaning | Default |
|---|---|---|
| Headroom beyond hottest/coldest | Room beyond the hottest and coldest reading, so they stay on the bar while an end waits inside the deadband | 0.3 °C |
| Minimum span | The bar is never narrower than this. This is the app's normal setting, also on the settings page | 5 °C |
| Spare room below a narrow scene | When the scene is narrower than the minimum span, the share of the spare room below it; the rest goes above | 20 % |

### Scale motion: how the bar's ends move

Each end follows its target with plain exponential smoothing.

| Control | Meaning | Default |
|---|---|---|
| Time to grow | Time constant while an end moves outwards | 0.3 s |
| Time to shrink | Time constant while an end moves inwards | 0.9 s |
| Deadband | An end stays put until its target is this far away | 0.3 °C |

### Readouts: hottest, coldest, centre and measurement points

One-euro filter: calm while the value is steady, fast once it really moves.

| Control | Meaning | Default |
|---|---|---|
| Cutoff while steady | Lower is calmer but slower | 0.4 Hz |
| Speed response (beta) | How much it speeds up on real changes; higher means less lag but more jitter | 0.3 |

## How to test

**Still scene.** Point the camera at a still scene. Watch the numbers on the colour bar and the hottest/coldest labels: the labels should stay inside the bar, and the bar's numbers should change slowly or not at all.

**Readout noise.** Aim at an evenly warm wall and watch the centre reading. Lower *Cutoff while steady* until the value stops flickering, then raise *beta* until a hand passing in front still shows up quickly.

**Responsiveness.** Bring a hot object (a mug of hot water, a hand) into the view and take it away again:

- The bar should widen within about a second and must not leave the hot spot off the scale for long. If it does, shorten *Time to grow* or add headroom.
- After the object leaves, the bar should narrow gently. If narrowing is too slow or too fast, adjust *Time to shrink*. If the bar keeps moving slightly on a still scene, raise the *Deadband*.

**Against the camera's own gain control (Tiny1-C).**

1. Turn on *Show the camera's own picture* and repeat the hot-object test. This shows how quickly and smoothly the camera adapts by itself. Switch back and compare the feel.
2. Record a step test: aim at a wall, start recording, wait about 10 s, hold a hot object in view for about 10 s, remove it, wait about 15 s, stop.
3. In the CSV, plot over time `scale_low` and `scale_high` (the app's bar) against `t_at_dark` and `t_at_bright` (the camera's range). Compare how long each takes to rise and to settle. Also plot `read_max` against `raw_max` to see how much the readout filter calms the hottest reading and how much delay it adds.
4. Record one test per setting change, so the files can be compared side by side. Each file's first line holds the parameters it was recorded with.

**Point test: the camera's mapping against the app's (Tiny1-C).** The step test shows the camera's range as a whole; the point test shows how the camera turns individual temperatures into brightness, and how that changes while the scene changes.

1. Set the app's palette to *White hot*, so the app's brightness (`app_luma`) is directly comparable with the camera's (`cam_y`).
2. Turn on *Show test points* and aim so the spots land on surfaces of different, steady temperatures (wall, desk, window, a warm device).
3. Start *Record point test* and hold the camera still. After about 10 s, bring a hot object into view away from M and A–D, hold it about 10 s, remove it and wait about 15 s. Stop.
4. Gain response: for each fixed spot, plot `t`, `cam_y` and `app_luma` over time. The spot's temperature stays the same, so any change in brightness is the gain control reacting to the hot object. Compare how far and how fast each picture moves, both when the object appears and when it leaves.
5. Mapping: for one moment, plot `cam_y` against `t` for all seven spots, and `app_lvl` against `t` next to it. This shows whether the camera's mapping is linear and where it puts black and white. Repeat for a moment while the hot object is in view.
6. Headroom: `hot_cam_y` and `cold_cam_y` show how close to full white and full black the camera puts the hottest and coldest spot. Compare with `hot_app_lvl` and `cold_app_lvl`, which sit below 255 and above 0 by the app's headroom.
7. Repeat with the settings you want to compare. The camera's columns are a fixed baseline, so the app's columns can be compared across files.

**Raw recording and analysis: the full picture.** The CSV tests sample a few spots; a raw recording keeps every pixel, so the camera's mapping can be fitted over the whole image and new questions answered later from the same data.

1. Use a scene with a small hot or cold object against a large even background (a mug of hot water against a wall). With temperatures spread evenly across the image, a linear mapping and histogram equalisation look the same, so the analysis cannot tell them apart.
2. Rest the camera on something so it does not move, and aim so the object will not cover M or A–D (they are drawn on screen while recording). The analysis uses spots whose temperature stays put to measure the gain control alone.
3. Start *Record raw frames* at 10 fps (the camera re-adapts within about 0.3 s, so 5 fps is too coarse). Wait about 5 s, then bring the object in and hold it for at least 5 s, take it out and wait at least 8 s. Repeat this three or four times, also with something cold if you have it (an ice pack). Stop and copy the folder with the adb command from the dialog.
4. Run `uv run tools/agc_analysis.py <folder>` (about a minute). It compares three pictures on the same frames: the camera's own, *Old* (the app before this branch, replayed from the recorded temperatures: each frame stretched linearly between its 0.5 % and 99.5 % temperatures) and the app as recorded. It writes into `<folder>/analysis`:
   - summary.txt: frame timing; which mapping describes the camera best (linear stretch, full histogram equalisation or plateau equalisation, with the best plateau); headroom of camera, Old and app; still periods with flicker and how often the colour bar's printed numbers change; and for every usable step the times to 10 %, 63 % and 90 % of the change, settling time and overshoot, for the scene, the camera's range, Old, the app and the fixed spots whose temperature stayed put.
   - ranges.png: scene, camera range, Old scale and app scale over time; steps dashed, still periods shaded.
   - points.png: camera, Old and app brightness at the fixed spots over time.
   - mapping.png: camera pixels' brightness against temperature at moments around each step, with the fitted plateau equalisation, Old and the app drawn over them.
   - steps.png: each step normalised, so the speeds can be compared directly.
   - per_frame.csv: the numbers behind the plots.
5. `--step` sets how large a jump (°C within 0.5 s) counts as a step (default 2); `--stride` sets on how many frames the mapping models are fitted (default about 100 frames).
6. To see what other mappings would look like, run `uv run tools/agc_compare.py <folder>`. It draws single frames side by side: the camera's own picture, *Old*, linear scales on the extremes and on the 1 %/99 % temperatures (with and without a 6.5 °C minimum span placed low), a knee (the 1 %/99 % scale over the middle 80 % of the range, the outliers out to the extremes squeezed into the top and bottom 10 %), plateau equalisation (50 px, and 20 px with the camera's contrast limit), full equalisation, and two versions with edge sharpening. A last panel plots brightness against temperature for each. Without options it picks a typical plain moment, the hottest and the coldest; `--at 5,15,40` picks the times in seconds. It writes compare_<time>s.png into `<folder>/analysis`. Each picture is that frame alone, with no smoothing over time.

How to read the step times: the 63 % time of a range row is its time constant, the number to match with the app's *Time to grow* and *Time to shrink*. The camera's range is read off its measured curve where brightness reaches about 5 % and 95 %, so it works for any curve shape. The spot rows show the visible brightness change at spots whose temperature did not change; they are the most direct measure of what you see. Steps only count when the scene then stays put for at least 1.5 s.

What the raw recording still does not cover: settings inside the camera module (gain mode, brightness, contrast) are not read, so note them yourself if you change them in another app. The camera's own sharpening and noise filtering shift individual pixels; fitting over the whole image averages this out but does not separate it from the gain control.

**Things to look out for:** the bar lagging behind fast scenes (panning across a room), small hot spots appearing at the edge of the bar, and a scene that has stopped changing but keeps "breathing" in colour.

## Findings

Six raw recordings with an InfiRay P2 Pro, all on 1 Dec 2026 with the *Default* settings of the time (scale on the extremes with 8 % plus 0.3 °C headroom, a spring of 0.5 s outwards and 3 s inwards, minimum span 2.2 °C), the *White hot* palette and lens shading correction off (so the app's temperatures match the uncorrected ones the camera's gain control works with). Each folder in testing_data has a _TEST-INFO.md with notes on the take.

| Recording | What | Length |
|---|---|---|
| `raw_20261201_003605` | Handheld, a first look | – |
| `raw_20261201_095341` | Still. Hot mug in view for 14 s, then an ice pack for 13 s, never covering M or A–D | 64 s |
| `raw_20261201_105430` | Still, close to a plain wall. A palm pressed on it, then the handprint fading | 144 s |
| `raw_20261201_111235` | Still, plain wall. A small ice cube far away (3–14 pixels, read as 13–19 °C because it is smaller than the optics resolve), in and out three times | 70 s |
| `raw_20261201_111556` | Still, plain wall. A lighter flame far away (about 20–70 pixels, 40–64 °C), in and out several times | 76 s |
| `raw_20261201_112322` | Handheld slow pan across a room | 45 s |

Besides the two tools, candidate mappings were replayed offline on the camera's own temperatures and compared with the camera's picture pixel by pixel; the speed and stability numbers come from the mug and ice pack recording.

### How the camera maps temperature to brightness

The camera's mapping has three parts:

1. **A contrast limit.** The camera never uses more than about 37 brightness levels per °C of the scene's spread. On the plain wall (spread 0.6–1 °C) the whole picture sits between brightness 45 and 65, and it stays at about 36 levels per °C while the handprint fades from a 4.8 °C to a 1 °C spread. A scene needs a spread of about 6.5–7 °C before the camera uses its full range. A linear scale behaves the same with a minimum span of about 6.5 °C.
2. **A narrow scene sits low.** When the scene does not fill the range, the camera does not centre it: its bulk sits at brightness 50–57 on every plain scene in all six recordings, a dark grey. Replayed as a linear scale, the spare room goes about 20 % below the scene and 80 % above it; 10 % or 30 % fit far worse. It is a share of the spare room, not a fixed brightness: as the scene widens, its coldest part moves down from about 45 to about 22. Measured share below, by the scene's 1–99 % spread:

   | Spread | handprint | ice cube | flame | pan | mug, ice pack | handheld |
   |---|---|---|---|---|---|---|
   | 0–2 °C | 0.19 | 0.19 | 0.19 | 0.20 | – | – |
   | 2–4 °C | 0.17 | – | – | 0.24 | 0.18 | 0.18 |
   | 4–6.5 °C | 0.09 | – | – | 0.21 | – | 0.10 |

   Up to 4 °C it holds within a few hundredths, and within one recording most frames are within ±0.02. Close to the limit it falls to about 0.1 in two recordings, but by then the spare room is so small that this moves the picture by about 5 brightness levels. Wide scenes are not centred either: they fill the whole range. Over 20 °C of spread the 1 % temperature sits at brightness 8–17, the 99 % temperature at 205–222 and the extremes at about 2 and 253, so there is no spare room to place.
3. **Plateau equalisation on wide scenes.** Once the scene is wide enough to fill the range, brightness follows plateau histogram equalisation rather than a linear stretch: temperatures with few pixels, like the gap between the wall and a hot mug, take up little brightness. On frames with an object in view this explains the camera's brightness far better than a linear stretch (R² 0.97 against 0.87); on plain scenes both fit about equally. Full equalisation without a plateau fits badly.

What part 3 means at the fixed spots of the mug and ice pack recording (background, about 22 °C, brightness 0–255):

| Fixed spots, mean brightness | plain scene | hot mug in view | ice pack in view |
|---|---|---|---|
| camera | 57 | 20 | 143 |
| Old | 43 | 7 | 217 |
| app (*Default*) | 78 | 31 | 188 |
| linear, fast symmetric | 64 | 14 | 206 |
| plateau equalisation, 50 px | 73 | 27 | 173 |

- No headroom on wide scenes: the camera's scale ends about at the scene's coldest and hottest. The few extreme pixels sit at full black or white.
- Linear against plateau equalisation, in short:
  - Linear: every 1 °C gets the same brightness step, so the colour bar has evenly spaced labels and a colour always means the same temperature for a given scale. Its weakness: one hot or cold object squeezes the rest of the scene into a few brightness levels (with the mug, the 21–25 °C wall gets about 33 of 255 levels).
  - Plateau equalisation: brightness is the share of pixels colder than a pixel, but each 0.06 °C step counts at most N pixels, so a flat wall cannot take over the whole range and empty temperature ranges get little. With the mug the camera gives the wall about 0–130. Its costs are listed under *Problems with plateau equalisation* below.

### Small hot and cold objects

- The camera does not ignore small objects: the 3–14-pixel ice cube goes full black and the 20–70-pixel flame full white, from the frame after they appear.
- But the background hardly moves. With the ice cube the wall goes from about 50 to 56–69; with the flame from 50 to 30–40. The app's background jumps from about 125 to 180–210 (ice) and from about 110 to 24 (flame), because its scale follows the extreme pixels all the way.
- With the flame in view the camera even stretches the wall's own contrast, from about 37 to 110–200 levels per °C: the wall's structure becomes clearly visible around the white flame. That is the plateau equalisation of part 3 at work. No linear scale can do this.
- A linear scale on the 1 % and 99 % temperatures (a percentile target) comes closest of the simple options: it clips the tiny object to full black or white and leaves the background where it was. Its cost: the hottest or coldest marker on such a tiny object sits outside the colour bar.

### Panning

- During the pan the camera's brightness at the scene's median temperature changes by about 1.0 per frame. The app as recorded changes by 0.8; 0.3 s smoothing by 1.2; 0.3 s smoothing with a 6.5 °C minimum span by 0.8. None looks jumpy compared with the camera.
- With 0.3 s smoothing the hottest or coldest point is more than 0.2 °C outside the bar in 10 % of frames; with 0.5 s in 16 %. The shorter time constant keeps up better.
- The bar's printed numbers change in 41–61 % of frames in every variant, because the scene really changes. The 6.5 °C minimum span keeps them steadiest.

### What the mappings look like

From the compare_*.png pictures in each recording's analysis folder:

- Plain wall: the camera shows a smooth dark grey with little structure. Every linear scale with the app's 2.2 °C minimum span shows a bright, grainy picture full of sensor noise and lens shading. The linear scale with a 6.5 °C minimum span placed low looks almost exactly like the camera.
- Hot mug or ice pack: all linear versions push the wall to nearly black (mug) or nearly white (ice pack), and details on the wall almost vanish. The camera keeps the wall mid-grey with visible structure. Plateau equalisation comes closest, but grainier than the camera, because the camera filters noise before its mapping.
- Small flame: the linear scale on the extremes turns the whole wall black around a white dot. The percentile version keeps the wall dark grey. The camera shows more wall structure than either; only plateau equalisation shows it too, and grainy.
- The knee (the 1 %/99 % scale over the middle 80 % of the range, the outliers out to the extremes squeezed into the top and bottom 10 %): on plain scenes it looks the same as the linear scale, because with nothing beyond the middle part's slope its ends just continue that slope. With the mug or the ice pack it barely helps: those objects cover far more than 1 % of the picture, so the 99 % or 1 % temperature lands inside the object and the wall stays nearly black or white. It can only make a difference with objects under 1 % of the picture, like the ice cube and the flame.
- Full equalisation is unusable anywhere: it turns sensor noise into grain.
- A large part of the camera's look is edge sharpening, not the mapping: a light and dark outline around objects and crisper edges. A simple unsharp mask on a linear picture reproduces this closely, without touching the colour bar.

### Problems with plateau equalisation

Plateau equalisation brings out the most detail with a large hot or cold object in view (the mug and ice pack frames), which is why the camera looks better there. But colour then stops meaning a fixed number of degrees, and that misleads exactly in the scenes where it looks best. The temperatures printed by the app (hottest, coldest, centre, points) would stay exact, because they come from the temperatures, not from the picture.

1. **Small differences look big, big ones look small.** Brightness goes to the temperatures many pixels have, not to the size of a difference. With the mug, the wall's 3 °C (22–25 °C) gets about 110 brightness levels, while everything from 28 to 40 °C shares about 25. A half-degree pattern on a wall can look like a strong cold spot (a false draught or damp patch), while a 30 °C and a 38 °C object look almost alike, which can hide that something runs hot.
2. **The same colour is not the same temperature from frame to frame.** The mapping is recomputed for every picture, so the wall changes brightness when the mug comes into view although its temperature does not. Two photos, or the frames of a video, suggest changes that did not happen; before-and-after checks become unreliable.
3. **"Halfway colour means halfway temperature" stops being true.** A colour bar with its low and high end invites that reading. Reading each pixel's temperature from its brightness on a linear bar between the scene's extremes is off by (typical, worst 5 % in brackets):

   | Frame | Span | plateau 50 px | plateau 20 px with contrast limit | camera's own picture |
   |---|---|---|---|---|
   | plain wall (mug and ice pack, 0 s) | 7 °C | 0.3 (0.8) °C | 0.1 (0.3) °C | 0.3 (0.7) °C |
   | hot mug (8.7 s) | 31 °C | 2.5 (4.6) °C | 1.4 (2.3) °C | 1.7 (3.5) °C |
   | ice pack (33.5 s) | 29 °C | 5.0 (6.2) °C | 4.0 (4.5) °C | 8.2 (10.0) °C |
   | ice cube (22.9 s) | 5.6 °C | 2.4 (3.2) °C | 2.6 (3.1) °C | 3.1 (3.3) °C |
   | flame (44.2 s) | 16 °C | 7.0 (9.8) °C | 5.8 (8.2) °C | 2.3 (5.0) °C |

   On plain scenes this is under 1 °C; with a distinct object in view it is 15–40 % of the span. In the ice pack frame the bar runs from −1 to 28 °C and the 21 °C room is drawn mid-grey, so it reads as about 13 °C. The camera has the same problem, but it shows no colour bar.
4. **Palette colours carry meaning.** With iron or rainbow, yellow and white read as hot. Equalisation pushes plain room-temperature surfaces into warm-looking colours because they hold most of the pixels.
5. **More visible noise.** Flat areas with many pixels get the most contrast, so sensor noise becomes grain (visible in the plateau panels of the compare pictures). The camera filters noise before its mapping; the app does not. The contrast limit reduces this.

A linear scale has none of these problems: a colour means the same temperature across the picture, between photos and over time, and its weak spot (one large object squeezing the rest) is limited by the minimum span and the choice of target.

### How fast the camera adapts

- Fast and symmetric. The camera's range follows a widening scene in 0.1–0.4 s (63 %) and a narrowing one in 0.1–0.6 s; it settles within about 0.5–0.8 s. The brightness at fixed spots takes slightly longer, about 0.5–0.7 s to 63 %, in both directions. Narrowing is not slower than widening.
- The camera is not perfectly calm either: on still scenes its brightness at the fixed spots changes by 0.2–1.3 per frame. On a plain wall, though, it is calmer than the app (0.3–0.6 against 1.2–1.9), because its contrast limit does not stretch the sensor noise.

### How the app (*Default*) compares

- Widening is close: 0.36–0.6 s to 63 % against the camera's 0.1–0.4 s. The spring adds about 0.2 s before anything moves, while the camera starts within a frame.
- Narrowing is far too slow: 3.4 s to 63 % and 6 s to settle, against the camera's 0.6 s. For several seconds after the mug or ice pack leaves, the background is drawn very dark or very bright (fixed spots at 144 right after the ice pack against the camera's 59).
- The 2.2 °C minimum span stretches a plain wall about three times as much as the camera does, so flat scenes look bright, contrasty and noisy (fixed spots around 110–135 against the camera's 50).
- The headroom (8 % plus 0.3 °C) makes the bar about 2.6–2.8 °C wider than the scene at each end.
- While the bar still drifts inwards, its printed numbers change in up to 90 % of frames, even though the scene is still. Once settled the app is the calmest.
- Old matched the camera's speed but ended its bar 1.6 °C below the hottest pixel, so the hottest label sat above the bar.

### Candidates replayed against the camera

Mean brightness difference to the camera over whole pictures (0–255), each frame on its own (no smoothing over time), on the camera's own temperatures:

| Candidate | handheld | mug, ice pack | handprint | ice cube | flame | pan | mean |
|---|---|---|---|---|---|---|---|
| linear, extremes ±0.3 °C, min span 2.2 °C | 23.5 | 23.3 | 43.8 | 75.4 | 49.9 | 42.7 | 43.1 |
| linear, extremes, min span 6.5 °C centred | 23.6 | 22.4 | 58.2 | 79.2 | 62.9 | 44.7 | 48.5 |
| linear, extremes, min span 6.5 °C, 20 % below | 23.6 | 22.4 | 5.3 | 19.5 | 9.9 | 20.4 | 16.8 |
| linear, 1–99 %, min span 6.5 °C, 20 % below | 25.4 | 26.5 | 5.0 | 5.1 | 8.8 | 14.2 | 14.2 |
| plateau 50 px, no contrast limit | 29.9 | 19.6 | 47.8 | 62.3 | 69.0 | 45.6 | 45.7 |
| plateau 20 px with the contrast limit, 20 % below | 22.4 | 14.7 | 5.6 | 9.1 | 13.0 | 20.4 | 14.2 |

- The minimum span with the low placement is the largest single improvement: the mean difference falls from 43 to 17. Centring the narrow scene instead makes it worse than no change.
- A percentile target helps mostly with the tiny ice cube (19.5 to 5.1), where the camera barely moves its background.
- The most faithful model (plateau with the contrast limit) is no better on average than the simple linear one. It wins on wide scenes with objects (mug and ice pack: 14.7 against 26.5) and loses on the pan.
- The span hardly matters between 5.5 and 7.5 °C (mean 14.8 to 13.9 in a second run on fewer frames); the placement does (10 % below: 22.5, 30 %: 25.5).

Earlier replay of the motion on the mug and ice pack recording (error at the five fixed spots; labels = share of frames on four still periods where the bar's printed low or high end changes):

| Motion | spot error | labels |
|---|---|---|
| app as recorded (*Default*) | 30.5 | 2 / 7 / 90 / 38 % |
| ema 0.3 s both ways, no deadband | 19.4 | 9 / 23 / 16 / 12 % |
| same with deadband 0.3 °C | 20.0 | 5 / 8 / 2 / 1 % |
| ema 0.5 s both ways | 20.0 | – |
| ema 0.3 s out, 1 s in | 22.4 | – |

### Headroom against none

- No headroom (the camera): full contrast, every brightness level shows something in the scene. But any rise clips to full white or black until the scale catches up, and with a deadband the hottest pixel can sit up to the deadband beyond the bar.
- Headroom (the app's *Default*): small rises fit without clipping and the markers sit visibly inside the bar, but the picture is flatter.
- With a percentile target headroom has little point: the target already clips the extremes on purpose, as the camera does. On narrow scenes the minimum span leaves plenty of room anyway.

### The P2 Pro's own app

Photos taken on 1 Dec 2026 with the camera maker's app, of the same desk scene (copies in testing_data/p2pro_app_20261201), plus a screenshot of a message it shows:

- **The colour bar switches the mapping.** In a colour palette (iron) the app can show a temperature bar with its low and high end ("Scale", with a lock icon to fix the range). Without it, about half of the picture sits in the coldest tenth of the palette; with it, the cooler half spreads over the first three tenths (cabinet from 0.00 to 0.11 of the palette, floor from 0.16 to 0.22), while warm areas hardly move. Measured by matching each pixel to the nearest colour on the bar.
- **The bar ends at the scene's extremes.** It read 62.9–86.9 °F while a measuring box over most of the scene read 63.0–86.4 °F, its maximum outside the box on the warmer laptop keys: little or no headroom.
- **No bar in the greyscale palettes.** In white hot and black hot the app refuses it: "Isotherm scale not available in Black-hot or White-hot status". There it shows the camera's own picture, made by the camera's gain control (the same picture as in the recordings above), and since that mapping is not linear and not known to the app, it cannot label it with temperatures. The white-hot photo has the camera's smooth, low-contrast look and markers, but no bar.

So the maker's app has two modes: without a bar, the camera's own gain control (probably just recoloured in colour palettes); with a bar, its own linear mapping from the coldest to the hottest point. It never shows a temperature bar next to the camera's non-linear mapping, which supports both the linear scale and the extremes as its ends. Caveat: two handheld JPEGs, so the camera moved a little between them, and the colour matching is approximate; the same pair with the camera resting still, or a raw recording, would confirm that the bar mode is exactly linear.

### Where the app should differ from the camera

Matching the camera was the way to find good settings, not the goal. Some of its habits suit a camera that shows no colour bar or temperatures, which the app does:

- **Linear instead of plateau equalisation**, for the reasons above.
- **The hottest and coldest marker inside the bar.** The camera clips a small object to full white or black, which hides all detail inside it; in the app that reads as a contradiction (a 64 °C marker on a bar that ends at 25 °C). The bar therefore ends at the hottest and coldest 3×3 average. A knee (the 1–99 % scale over most of the bar, the outliers squeezed into its ends) was tried as an alternative and dropped: it only helps with objects under 1 % of the picture, needs an uneven bar and more code, and leaves part of the bar unused on most scenes. The P2 Pro's own app also uses a plain linear bar between the extremes (see *The P2 Pro's own app*).
- **A smaller minimum span than the camera's 6.5 °C.** The camera's limit is what makes a flat wall smooth, but it also hides what an app should show: a draught at a window, studs behind plaster, a fading handprint. About 5 °C is a compromise. The span hardly changes the match with the camera between 5.5 and 7.5 °C, and going much lower shows the sensor noise the camera filters out. The low placement stays: warm things, the usual thing people look for, show bright at once without the scale moving.
- **Shrink slower than grow.** The camera adapts in about 0.3 s both ways, so a hot object moving in and out at the edge of the view makes the whole picture brighten and darken with it. Shrinking in about 0.9 s steadies the picture, keeps the extremes inside the bar more often and costs little against the camera (spot error 22.4 for 0.3 s out and 1 s in, against 20.0 for 0.3 s both ways).
- **Edge sharpening only as an option.** It is much of the camera's crisp look, but it adds light and dark halos around hot objects that are not temperature differences, and it boosts noise.

## Conclusion

Proposed display AGC: a linear colour bar that takes over the camera's habits that help (a contrast limit, narrow scenes drawn low, fast adaptation) and deliberately departs from it where the app's colour bar and readouts need something else.

- **Mapping: linear.** Not plateau equalisation: its extra detail comes at the price of colours that no longer mean a fixed temperature, within a picture, between photos or over time (see *Problems with plateau equalisation*).
- **Minimum span 5 °C, narrow scenes placed low.** When the scene is narrower, 20 % of the spare room goes below it and 80 % above, so a plain wall is a calm dark grey instead of a bright, noisy picture. This is the largest single improvement. 5 °C is a little below the camera's 6.5 °C, so small differences on plain surfaces stay visible. The minimum span stays a user setting; 5 °C becomes its default.
- **Target: the hottest and coldest 3×3 average, with 0.3 °C of headroom** (the same as the deadband), so the markers stay on the bar while an end waits inside the deadband. The cost: a tiny hot or cold object stretches the whole scale and the background darkens or brightens with it, less so with the wider minimum span. The P2 Pro's own app does the same when it shows a temperature bar.
- **Motion:** plain smoothing (ema), 0.3 s while an end grows and 0.9 s while it shrinks, a 0.3 °C deadband, no jump-out. Growing as fast as the camera keeps the extremes in the bar during pans; shrinking a little slower stops the picture pumping when something moves in and out at the edge of the view.
- **Readouts:** keep the one-euro filter; these recordings do not test it.
- **Maybe later:** edge sharpening as an option, not the default.
- **To consider: capped plateau equalisation while the colour scale is hidden.** When the colour bar is not shown, nothing on screen claims that a colour means a temperature, so the picture could use the capped plateau equalisation (20 px, with the camera's contrast limit) to show more detail around large hot or cold objects, as the camera and the P2 Pro's own app do. As soon as the colour bar is shown, it switches to the linear scale above, so the bar's numbers stay true. An advanced setting would turn this off; off means always linear. Open points before building it: how the switch looks when the bar is turned on or off (a smooth blend or an instant change), whether photos and videos follow what is on screen, and noise in flat areas, since the app does not filter noise as the camera does.

## Open questions

1. **The camera's own settings.** Gain mode (high or low), brightness, contrast and edge sharpening are not recorded. The contrast limit and the low placement of narrow scenes may well be these settings at their defaults; if they are changed in another app, the numbers above may shift. Note them if they change.
2. **Shutter calibration.** The camera's periodic shutter (FFC) briefly freezes the picture and shifts temperatures. No recording shows yet how the camera's or the app's AGC reacts to it.
3. **Readout filter.** Not assessed by these recordings; the *Readout noise* test above covers it.
4. **Analysis tool on narrow scenes.** agc_analysis.py reads the camera's range where its brightness reaches 5 % and 95 %. On scenes narrower than about 6.5 °C the camera never gets there, so that estimate is meaningless (spikes in ranges.png of the pan, huge "headroom" for the flat-wall takes). The numbers above for those recordings come from the pictures directly; the tool still needs a fix.

## Where the code is

- `lib/probe/display_agc.dart`: the scale's parameters, its motion and the readout filter. This part stays.
- `lib/probe/agc_lab.dart`, `lib/probe/native_agc.dart`, `lib/probe/raw_recorder.dart`, `lib/app/agc_panel.dart`: the temporary panel, the comparison with the camera's own picture and the recorders. These go away once the defaults are settled.
- `tools/agc_analysis.py`: the analysis of raw recordings.
- `tools/agc_compare.py`: side-by-side pictures of candidate mappings on a raw recording.
