# Display AGC: how to test

**Still scene.** Point the camera at a still scene. Watch the numbers on the colour bar and the hottest/coldest labels: the labels should stay inside the bar, and the bar's numbers should change slowly or not at all.

**Printed numbers.** Aim at an evenly warm wall and watch the centre reading: it should hold still between updates and rarely change in the last digit. Then shake the camera with the centre near a hot spot: every number should stay readable. If a reading feels sluggish, raise *Readouts* under *Printed numbers*; if it is hard to read, lower it.

**Responsiveness.** Bring a hot object (a mug of hot water, a hand) into the view and take it away again:

- The bar should widen within about a second and must not leave the hot spot off the scale for long. If it does, shorten *Time to grow* or add headroom.
- After the object leaves, the bar should narrow gently. If narrowing is too slow or too fast, adjust *Time to shrink*. If the bar keeps moving slightly on a still scene, raise the *Deadband*.

**Against the camera's own gain control (Tiny1-C).**

1. Turn on *Show the camera's own picture* and repeat the hot-object test. This shows how quickly and smoothly the camera adapts by itself. Switch back and compare the feel.
2. Record a step test: aim at a wall, start recording, wait about 10 s, hold a hot object in view for about 10 s, remove it, wait about 15 s, stop.
3. In the CSV, plot over time `scale_low` and `scale_high` (the app's bar) against `t_at_dark` and `t_at_bright` (the camera's range). Compare how long each takes to rise and to settle. Also plot `read_max` (the hottest reading as printed) against `raw_max` (every frame's own) to see how the printing holds and averages it.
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
