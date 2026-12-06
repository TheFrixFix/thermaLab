# Display AGC: overview

Branch `research/display-agc`. AGC (automatic gain control) is how a thermal image's colour mapping adapts to the scene. This branch works on the app's own version of it: how the automatic colour scale follows the scene, and how the temperature readings on screen (hottest, coldest, centre, points) are calmed so they stop jumping around. The aim is behaviour that feels like the camera's built-in gain control. Only the display changes; the measured temperatures do not.

The files are numbered by reading order, not by date; the gaps leave room for more.

| File | Contents |
|---|---|
| [20-tuning-panel.md](20-tuning-panel.md) | The temporary tuning panel in the app: its controls and defaults |
| [30-how-to-test.md](30-how-to-test.md) | Test procedures: still scene, step and point tests, raw recordings and the analysis tools |
| [40-camera-agc.md](40-camera-agc.md) | The recordings, and how the camera's own gain control maps temperature to brightness and how fast it adapts |
| [50-app-against-camera.md](50-app-against-camera.md) | The app's display AGC against the camera, and candidate mappings replayed on the recordings |
| [60-p2-pro-app.md](60-p2-pro-app.md) | What the camera maker's own app does |
| [70-noise-and-shutter.md](70-noise-and-shutter.md) | Where the picture's noise comes from, which filters remove it without smoothing, and what the shutter calibration does to the AGC |
| [75-phone-test.md](75-phone-test.md) | The chosen settings tried on the phone, and what changed: faster growing, narrow scenes lower, printed numbers updated twice a second as averages instead of the one-euro filter |
| [80-open-questions.md](80-open-questions.md) | What the recordings do not answer yet |
| [90-conclusion.md](90-conclusion.md) | Where the app should differ from the camera, and the chosen display AGC |

## Where the code is

- `lib/probe/display_agc.dart`: the scale's parameters, its motion and how often the printed numbers change. This part stays.
- `lib/probe/agc_lab.dart`, `lib/probe/native_agc.dart`, `lib/probe/raw_recorder.dart`, `lib/app/agc_panel.dart`: the temporary panel, the comparison with the camera's own picture and the recorders. These go away once the defaults are settled.
- `tools/agc_analysis.py`: the analysis of raw recordings.
- `tools/agc_compare.py`: side-by-side pictures of candidate mappings on a raw recording.
- `research/tools/`: the scripts behind [70-noise-and-shutter.md](70-noise-and-shutter.md); its *Scripts* section lists them.
