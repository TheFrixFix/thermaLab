# Display AGC: recordings and the camera's own gain control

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

## How the camera maps temperature to brightness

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

## Small hot and cold objects

- The camera does not ignore small objects: the 3–14-pixel ice cube goes full black and the 20–70-pixel flame full white, from the frame after they appear.
- But the background hardly moves. With the ice cube the wall goes from about 50 to 56–69; with the flame from 50 to 30–40. The app's background jumps from about 125 to 180–210 (ice) and from about 110 to 24 (flame), because its scale follows the extreme pixels all the way.
- With the flame in view the camera even stretches the wall's own contrast, from about 37 to 110–200 levels per °C: the wall's structure becomes clearly visible around the white flame. That is the plateau equalisation of part 3 at work. No linear scale can do this.
- A linear scale on the 1 % and 99 % temperatures (a percentile target) comes closest of the simple options: it clips the tiny object to full black or white and leaves the background where it was. Its cost: the hottest or coldest marker on such a tiny object sits outside the colour bar.

## Panning

- During the pan the camera's brightness at the scene's median temperature changes by about 1.0 per frame. The app as recorded changes by 0.8; 0.3 s smoothing by 1.2; 0.3 s smoothing with a 6.5 °C minimum span by 0.8. None looks jumpy compared with the camera.
- With 0.3 s smoothing the hottest or coldest point is more than 0.2 °C outside the bar in 10 % of frames; with 0.5 s in 16 %. The shorter time constant keeps up better.
- The bar's printed numbers change in 41–61 % of frames in every variant, because the scene really changes. The 6.5 °C minimum span keeps them steadiest.

## What the mappings look like

From the compare_*.png pictures in each recording's analysis folder:

- Plain wall: the camera shows a smooth dark grey with little structure. Every linear scale with the app's 2.2 °C minimum span shows a bright, grainy picture full of sensor noise and lens shading. The linear scale with a 6.5 °C minimum span placed low looks almost exactly like the camera.
- Hot mug or ice pack: all linear versions push the wall to nearly black (mug) or nearly white (ice pack), and details on the wall almost vanish. The camera keeps the wall mid-grey with visible structure. Plateau equalisation comes closest, but grainier than the camera, because the camera filters noise before its mapping.
- Small flame: the linear scale on the extremes turns the whole wall black around a white dot. The percentile version keeps the wall dark grey. The camera shows more wall structure than either; only plateau equalisation shows it too, and grainy.
- The knee (the 1 %/99 % scale over the middle 80 % of the range, the outliers out to the extremes squeezed into the top and bottom 10 %): on plain scenes it looks the same as the linear scale, because with nothing beyond the middle part's slope its ends just continue that slope. With the mug or the ice pack it barely helps: those objects cover far more than 1 % of the picture, so the 99 % or 1 % temperature lands inside the object and the wall stays nearly black or white. It can only make a difference with objects under 1 % of the picture, like the ice cube and the flame.
- Full equalisation is unusable anywhere: it turns sensor noise into grain.
- A large part of the camera's look is edge sharpening, not the mapping: a light and dark outline around objects and crisper edges. A simple unsharp mask on a linear picture reproduces this closely, without touching the colour bar.

## Problems with plateau equalisation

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

## How fast the camera adapts

- Fast and symmetric. The camera's range follows a widening scene in 0.1–0.4 s (63 %) and a narrowing one in 0.1–0.6 s; it settles within about 0.5–0.8 s. The brightness at fixed spots takes slightly longer, about 0.5–0.7 s to 63 %, in both directions. Narrowing is not slower than widening.
- The camera is not perfectly calm either: on still scenes its brightness at the fixed spots changes by 0.2–1.3 per frame. On a plain wall, though, it is calmer than the app (0.3–0.6 against 1.2–1.9), because its contrast limit does not stretch the sensor noise.
