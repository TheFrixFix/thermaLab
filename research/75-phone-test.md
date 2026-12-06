# Display AGC: the chosen settings on the phone

Tried on 5 Dec 2026 with a P2 Pro on a Pixel 6a, with the defaults in [20-tuning-panel.md](20-tuning-panel.md) and the scale as proposed in [90-conclusion.md](90-conclusion.md).

## Readouts: calm on a still scene

The one-euro filter at its defaults (cutoff 0.4 Hz, beta 0.3) kept the hottest, coldest, centre and point readings calm on a still scene and quick to follow a hand. It was later replaced anyway, see *Readouts while the camera shakes* below.

## Spare room below a narrow scene: 10 %

Lowered from 20 % on the phone, so a plain scene sits lower on the bar. In the replays against the camera 10 % was further from the camera's picture than 20 % (see [50-app-against-camera.md](50-app-against-camera.md)); it was chosen by eye, not to match the camera.

## Time to grow: 0.1 s

First set to 0.35 s, then, after the blown-out hand below, compared at 0.05 s, 0.1 s and 0.35 s on the phone. 0.1 s was preferred and is now the default.

## The bar's numbers change too often

**Seen:** the numbers at the ends of the colour bar update so often that they cannot always be read.

**Why:** the labels print the bar's ends exactly as they move. While an end is still (inside the deadband) its number holds, but once the target crosses the deadband the end glides towards it, about 1 s to settle at the 0.35 s used then and nearly 3 s at 0.9 s, and its printed number changes on almost every frame of that glide. With a hand or anything else moving in the view the targets keep crossing the deadband, so an end is gliding most of the time. The earlier replay in [50-app-against-camera.md](50-app-against-camera.md) counted label changes only during still periods (1–8 % of frames with the deadband), so it missed this.

**Options:**

- **Limit how often the labels update**, for example twice a second, printing the end's position at that moment. Simple and keeps the bar as it is; during a glide the printed number can trail the colours by a fraction of a degree.
- **Label hysteresis:** the printed number only changes once the end has moved a whole display step (0.5 or 1 degree) from it. Calm while the end creeps, but a long glide still changes it several times.
- **Print where the end is heading** (its target) rather than where it is. One change per move, but the colours and the numbers disagree until the glide ends.
- **Move the ends in whole-degree steps:** colours and numbers always agree and change only per step, but the picture's brightness then jumps in steps too.

Chosen: a plain cap on how often the numbers change, 2 times per second (*Colour bar* under *Printed numbers* in the panel). Each change prints the bar's ends at that moment, so numbers and colours agree whenever the numbers change. Faster growing (next section) also shortens the glides that cause most of the changes.

## A hand is blown out for a moment

**Seen:** a hand moved in front of a plain background shows overexposed (flat top colour) at first and then comes down to normal. In the P2 Pro's own app it never seems to blow out.

**Why:** on a plain wall at 20 °C the bar sits at the 5 °C minimum span placed low, about 19–24 °C. A hand at about 33 °C is far above its top, and everything above the top is drawn in the top colour. The top end then grows with plain exponential smoothing: at 25 fps and 0.35 s it covers about 11 % of the remaining way per frame, 63 % after 0.35 s, and the hand only fits inside the bar (gap below the 0.3 °C headroom) after about 1.2 s. For most of that second the hand is a flat white blob.

The camera's own picture behaves the same way: with *Show the camera's own picture* the hand is also blown out at first and then comes down, although its gain control starts within a frame and reaches 63 % in 0.1–0.4 s ([40-camera-agc.md](40-camera-agc.md)). So the app's defaults match the camera here. The P2 Pro's own app does not do better: in the iron palette with its temperature bar shown, a hand entering the view at first turns grey, a colour that is not on the iron palette at all, before the bar catches up. It seems to draw values outside its bar in a separate colour rather than clipping them, so it also lags, just less visibly.

**Options:**

1. **Grow instantly, shrink slowly:** an end that would leave the hottest or coldest point outside the bar jumps to it in the next frame; narrowing keeps its 0.9 s glide. Nothing is clipped for more than a frame, and the label changes once instead of over a glide. Cost: the background darkens in one step when the hand enters; this is where the app would deliberately differ from the camera, which matches its picture over a fraction of a second instead. The panel's shortest time to grow (0.05 s, about 55 % of the way per frame) comes close and can be tried now.
2. **Cap the clip:** grow at the normal speed, but never let the hottest or coldest point fall more than a small margin outside the bar. Softer than 1 for small rises, the same as 1 for a hand.
3. **A soft top while catching up:** squeeze the values above the bar into the last few percent of the palette so the hand keeps its shape. Dropped: the bar would show a wrong range while it catches up, the same objection as the knee in [90-conclusion.md](90-conclusion.md).

Chosen: neither yet. A time to grow of 0.1 s (about 33 % of the way per frame, the hand inside the bar after about 0.35 s) was preferred on the phone over 0.05 s, so plain smoothing stays and options 1 and 2 are not needed for now.

**Still to check:** how fast the P2 Pro's app adapts with its bar shown. A slow-motion phone video of both apps with the same hand movement would answer it.

## Readouts while the camera shakes

**Seen:** the readings are solid on a still scene, even with the cutoff raised to 1 Hz, but with the centre over a hot spot and the camera moving or shaking, the centre reading can still change faster than the eye can follow.

**Why:** that is what the speed response (beta) is for. The filter's cutoff is the cutoff while steady plus beta times how fast the reading is changing (°C per second, itself smoothed at 1 Hz). Shaking over a hot spot swings the centre between the spot and its background, tens of degrees within a fraction of a second, so the cutoff rises to tens of Hz and the filter lets almost every frame through. The filter cannot tell this from a real move to a new target; both are fast, large changes.

**Options:**

- Lower beta (0.05–0.1): fast swings are smoothed more, at the cost of lag when the camera really moves to a new target.
- A ceiling on the cutoff, so even fast changes are smoothed a little.
- Limit how often the printed readings update, the same as for the bar's numbers above.

Tried on the phone: neither beta nor the cutoff while steady made a visible difference, on a still scene or while shaking.

That fits the noise: a reading is the mean of 3×3 pixels, each with about 0.03 °C of noise over time ([70-noise-and-shutter.md](70-noise-and-shutter.md)), so a reading has about 0.01 °C, far below the 0.1 °C the screen shows. On a still scene there is little for the filter to do, and while shaking it lets go by design. What remains useful is some averaging: it keeps the last digit from flipping when a reading sits on a rounding boundary, may matter on noisier cameras, and makes each printed number stand for a stretch of time rather than one frame.

Chosen: no filter over time. The readouts change at most twice a second, the same as the colour bar, each time to the mean of the frames since their last change, about 12 at 25 fps. That calms noise by about 3.5 times and adds no lag beyond the half second between changes. The two filter settings are gone; *Readouts* under *Printed numbers* sets the rate. Logs and exports now keep every frame's own reading.

