# Display AGC: the tuning panel

Everything is tuned live from a temporary panel. Once good values are found, they become the defaults and the panel is removed.

Open the panel with the **sliders button** at the top right of the main screen; it works only while the camera streams. The image stays visible above the panel and every change applies at once. Settings are remembered across restarts, except "Show the camera's own picture".

The panel holds only the parameters of the chosen method (see [90-conclusion.md](90-conclusion.md)): a linear colour scale from the coldest to the hottest reading, a minimum span placed low, exponential smoothing and how often the printed numbers change. **Reset to defaults** sets all of them, including the minimum span, back to the defaults below.

## Live numbers (read only)

- **Scale**: the colour bar's current low … high.
- **Readout**: the coldest and hottest values as printed on screen.
- **Camera dark/bright**: average temperature of the darkest and brightest 1% of pixels in the camera's own picture, roughly the bottom and top of the camera's scale. Tiny1-C cameras only.
- **Camera linear fit**: the camera's range estimated by fitting picture brightness against temperature. R² near 1 means the camera's mapping is close to linear and the fit can be trusted. Works best with a grey camera palette.
- **Camera brightness**: mean picture brightness and its 1–99 % spread (0–255).

## Comparison and recording

- **Show the camera's own picture**: replaces the app's image with the picture the camera colours itself, using its built-in gain control. Tiny1-C cameras only.
- **Record step test / Stop and share**: records one CSV row per frame and opens the share sheet when stopped. The file also stays on the phone in the app's external files folder under `agc`.
- **Record point test / Stop and share**: records one CSV row per frame with both pictures sampled at seven spots: the fixed spots M (middle) and A–D (a quarter of the way in from each corner), plus the hottest and coldest marker where the app shows them. For each spot it records position, temperature, the camera picture's brightness, the spot's level on the app's colour bar (0 bottom … 255 top) and the brightness of the colour the app draws. Each value is a 3×3 average. Saved and shared like the step test, with file names starting `points_`.
- **Show test points**: draws M and A–D on the image so you can aim the camera before recording. They are always shown while any recording runs, together with a red REC badge at the top of the main screen that names the running recordings and their time. Recordings keep running when the panel is closed; reopen it to stop them.
- **Record raw frames / Stop raw recording**, with **5 fps / 10 fps / all**: saves complete frames (the camera's picture and its own temperatures exactly as received, plus the app's temperatures, scale and markers) for offline analysis. Each frame is about 300 KB, so 40 s at 5 fps is about 60 MB; "all" keeps every frame. When it stops, a dialog shows the folder on the phone and the adb command to copy it. All three recorders can run at the same time.

## Scale: what the bar spans

The bar is linear and ends at the hottest and coldest 3×3 average.

| Control | Meaning | Default |
|---|---|---|
| Headroom beyond hottest/coldest | Room beyond the hottest and coldest reading, so they stay on the bar while an end waits inside the deadband | 0.3 °C |
| Minimum span | The bar is never narrower than this. This is the app's normal setting, also on the settings page | 5 °C |
| Spare room below a narrow scene | When the scene is narrower than the minimum span, the share of the spare room below it; the rest goes above | 10 % |

## Scale motion: how the bar's ends move

Each end follows its target with plain exponential smoothing.

| Control | Meaning | Default |
|---|---|---|
| Time to grow | Time constant while an end moves outwards | 0.1 s |
| Time to shrink | Time constant while an end moves inwards | 0.9 s |
| Deadband | An end stays put until its target is this far away | 0.3 °C |

## Printed numbers

The numbers on screen change only a few times per second, however fast the values behind them move, so they can be read while the camera moves. A readout changes to the mean of the frames since its last change, which also calms the sensor noise; the colour bar's numbers change to the bar's ends at that moment, so they match the colours. Only what is drawn is held: the picture follows the scale every frame, and logs and exports keep every frame's own value.

| Control | Meaning | Default |
|---|---|---|
| Readouts (hottest, coldest, centre, points) | How often they change, each time to the mean of the frames in between | 2 per s |
| Colour bar | How often the bar's numbers change | 2 per s |
