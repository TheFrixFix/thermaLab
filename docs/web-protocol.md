# Web viewer protocol

The phone serves `assets/web/index.html` and a WebSocket at `/ws`.
Code: `lib/capture/live_server.dart`, `lib/capture/capture_service.dart`.

- **Phone → browser:** one binary message per frame:
  `[uint32 LE header length][header JSON][pad to even][int16 LE grid]`. The
  grid holds temperatures in 0.1 °C in sensor orientation, row-delta coded so
  that WebSocket compression shrinks it well. The header carries the scale twice: `lo` and `hi`, which the picture is coloured with on every frame, and `barLo` and `barHi`, the scale's printed ends, which change only a few times per second like the numbers on the phone. `noise`, `noiseCap` and `noisePasses` are the threshold and speckle limit in °C of the phone's picture noise filter and how often it runs, all null while it is off: the grid stays unfiltered so the browser's readouts are, and the browser runs the same 3×3 sigma filter with these values on its picture (see `NoiseFilter`). Since the grid comes in 0.1 °C steps, the browser raises the threshold to at least one step, so its picture approximates the phone's rather than matching it pixel for pixel. Then markers, timestamp, settings, the corrections (`corrections`, empty until the camera reports them, and `family`, since Xtherm cameras keep the distance in whole metres), recording, sound and CSV state, and the palette as a
  colour table whenever it changes. All temperatures (grid, scale, markers,
  scale settings) are in °C whatever the display unit; the browser converts
  them using the `temperatureUnit` setting (`celsius`, `fahrenheit`,
  `kelvin`), which it can also `set`.
  `noiseFiltering` is the noise filter level (`off`, `light`, `normal`), which the browser can `set`. `sharpening` is the edge sharpening level (`off`, `light`, `medium`, `strong`), which the browser can `set`; `sharpenAmount` is its strength and `sharpenNoiseFloor` the noise threshold in °C, which the browser applies to its own picture with the same filter as the phone.
  Of the two rotations in the settings, `quarterTurns` is the phone's image rotation, which the browser's rotate button `set`s, and `pictureTurns` the turns the browser draws the picture with: the reading orientation of photos and videos, which also takes the phone's display orientation and mirroring into account.
- **Browser → phone:** JSON commands, `{"c": "ack"}` after each frame (flow
  control, at most two frames in flight) and remote-control commands such as
  `shutter`, `photo`, `record`, `csv`, `csvNew`, `add`, `move`, `remove` and
  `set` (key/value: the display settings from the header, plus `csvEnabled` and `csvInterval` for the CSV log and `recordAudio`, which may make the phone ask for the microphone permission and is refused while a video is recording, since a video keeps the sound setting it started with). `fixedMin` and `fixedMax` (°C) are kept within -20..200 °C and at least 0.5 °C apart: an end set past the other stops just short of it, since a range whose ends meet or cross would leave the scale on auto.
  Corrections: `{"c": "correct", "k": NAME, "v": VALUE, "commit": BOOL}` with NAME one of `emissivity` (0.1..1), `distance` (0..20 m), `reflectedTemp` (-20..100 °C), `airTemp` (-20..60 °C) and `humidity` (0..1); the phone clamps VALUE to these ranges, the same as its sliders, and ignores values that are not finite; `commit` false while a slider is dragged, so the camera is written only on release. `correctReset` sets them back to the defaults. `shadingMeasure` measures the lens shading (about three seconds; the reply toast says how it went) and `shadingRemove` deletes it.
- **HTTP:** `/csv` returns the current or last CSV log, `/csvdata?from=N` the
  log rows from index N as JSON for the live table, temperatures in °C. The
  CSV file itself is written in the display unit.
