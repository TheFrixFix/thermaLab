<p align="center">
  <img src="assets/icon/icon.png" width="128" alt="thermaLab icon">
</p>

# thermaLab

An Android app for USB-C thermal cameras of the **InfiRay** family, made for
the **T2S+** and also supporting the **P2 Pro**, **Topdon TC001** and related
models. It works without the vendor apps. It shows real temperatures, takes
photos, videos and temperature logs, and streams a live view with remote
control to any browser in your Wi-Fi.

<img width="300" alt="image" src="https://github.com/user-attachments/assets/04cb02fd-67e5-496b-9afa-c2e3e9b3a9ab" />


## Features

- **Live thermal view** with centre, hottest and coldest spot, a scale
  and a timestamp in the picture
- **Measurement points**: long-press to add, drag to move, drag onto the bin to
  delete (up to 8)
- **Real temperatures** from the camera's factory calibration; no manual
  calibration needed. Readings agree with the vendor app to within about 2 °C.
- **Automatic shutter correction**, repeated on its own while the camera
  warms up; can be switched off, e.g. for recordings without clicks
- **Lens shading correction** against warmer edges and a cooler centre
- **Photo and video** (H.264, optional microphone sound) into the gallery
  album *thermaLab*, including all markers
- **CSV temperature log** of hottest, coldest, centre and every measurement
  point over time
- **Live stream in the browser**: a sharp view drawn in the browser itself,
  temperature under the mouse pointer, live table and line graph of the
  temperature log, photo and CSV download with your own file name patterns
- **Remote control** from the browser: set and move points, trigger the
  shutter, take photos, record video and CSV, change display settings.
  Files are always saved on the phone.
- **All settings in one sheet with live preview**: it floats over the lower part of the picture, which keeps its place and size, so every change shows at once. Show or hide clock, scale and each marker, move clock and scale on the full-size picture, rotate and mirror the image, turn only the clock, scale and labels for landscape use, by hand or automatically as the phone turns, choose the palette, edge sharpening, the label outline and a detailed or simple scale
- Fixed or automatic scale with a minimum auto range (5 °C by default). The automatic scale glides like a camera's gain control: it widens quickly, narrows a little more slowly and keeps the hottest and coldest reading on the bar. A plain scene narrower than the minimum auto range is drawn in the lower part of the scale, so anything warmer shows up bright at once. Under *Settings › Scale*, *Auto adjustment speed* makes it calmer or faster
- **Noise filter** for the picture: smooths the grain on plain surfaces (about three quarters of it at the default level) without softening edges or small hot spots. Only the colours are smoothed; every temperature shown, logged or exported stays unfiltered. Off, light or normal (default) under *Settings › Look*
- **Temperatures in °C, °F or K** everywhere: image, scale, photos,
  videos, browser view, CSV log

## Supported hardware

The app recognises the camera on its own: first by its USB ID, otherwise by
the shape of the video stream it offers.

| Camera | USB ID | Protocol | Status |
|---|---|---|---|
| InfiRay / Xinfrared T2S+ V2 ("T2S+_A2") | `04b4:0100` | Xtherm | tested |
| T2S+ V2, other IDs seen in the wild | `1514:0001`, `3474:6002` | Xtherm | should work, untested |
| InfiRay P2 Pro | `0bda:5830` | Tiny1-C | tested |
| Topdon TC001 (same module and USB ID as the P2 Pro) | `0bda:5830` | Tiny1-C | should work, untested |
| Other Xtherm cameras: T2S+ V1, T2L, T3S, T3Pro, HT-301 (256, 384 or 640 px wide) | various | Xtherm | detected by stream size, untested |
| Other Tiny1-C modules (picture and temperatures in one double-height stream) | various | Tiny1-C | detected by stream size, untested |

Reports from owners of the untested cameras are very welcome: *Settings › More › Diagnostics → Export* produces a file with everything needed, including the app version.

Any Android phone with USB-C host support and Android 7.0 or newer should do.
Development and testing happened on a Xiaomi phone with Android 16.

## Installation

Download the APK from the
[releases page](https://github.com/thezenox/thermaLab/releases) and install
it. Android asks you to allow installing apps from this source.

Or build it yourself, see [Development](docs/development.md#building).

## Using the app

### First start

1. Plug in the camera. Android offers to open thermaLab; tick "always" if you
   like.
2. Allow **camera** access (Android only grants USB access to video devices to
   apps with this permission) and **USB** access to the camera.
3. The app recognises the camera and connects on its own. A T2S+ first runs a
   shutter correction; a loading screen shows until the image is clean.
4. On the very first start the app offers to set up the lens shading
   correction (see below). You can also do it later.

The camera needs one to two minutes to warm up. During that time it drifts
quickly; the app re-calibrates more often, so expect a few shutter clicks.

### Main screen

| Control | Action |
|---|---|
| **PHOTO / VIDEO** | Chooses what the release button does. |
| **Microphone** (right of VIDEO, video mode only) | Records sound with videos on or off. The first time you switch it on, Android asks for microphone access; the app never asks otherwise. During a recording a small microphone next to the time shows whether sound is being recorded. |
| **Release button** | White: takes a photo (a short flash confirms it). Red dot: starts a video; a red square stops it, the elapsed time shows above. Photos and videos include all markers and go to the gallery album *thermaLab*. |
| **Shutter** | Closes the shutter and re-calibrates the image. Use it if the picture gets streaky or after big temperature changes. |
| **Settings** | Opens and closes the settings sheet, see below. |

In the picture:

- **+** centre temperature
- **▲** (red) hottest and **▽** (blue) coldest spot. They follow the scene smoothly and ignore changes below 0.2 °C, so they do not jump around on evenly warm surfaces. Each label reads the spot its marker points at; like the centre and the points, a reading is the mean of a 3×3 spot. All numbers on the image, including the scale's, change twice a second (*Text update rate* in *Settings › Scale*) so they stay readable while the camera moves; a reading shows the average since its last change. The scale's numbers also change at once when the colours have moved away from them, and a photo's scale shows exactly the range of that frame.
- **Numbered yellow discs** are your measurement points.

### Settings sheet

**Settings** opens all settings in one sheet. It floats over the lower part of the picture and stops above the release button, so the picture does not move and you can still take photos, switch between PHOTO and VIDEO and turn the microphone on or off. Every change shows in the picture at once. While you drag a slider, the rest of the sheet turns transparent so you see its effect on the whole picture. Drag the handle or the tab row to resize it: the sheet follows your finger and settles at half or full height, or closes when pulled down. Tap the picture, the cross or **Settings** again, or use Back, to close it.

- **Look**: colour palette; image elements (clock, scale, centre, hottest and coldest marker) on or off; *Move clock and scale*; *Noise filter* (off, light or normal; normal by default); *Sharpen edges* (off, light, medium or strong; medium by default: a filter to make outlines crisper, for a slightly less accurate image); orientation; label outline (shadow, normal or thick)
- **Scale**: temperature unit (°C, °F or K); auto range, which follows the scene, or fixed range; auto adjustment speed; *Detailed* scale (five labelled temperatures on a dark plate) or *Simple* (only the bar with its limits in large labels), and for the simple one where the unit goes; how often the numbers on the picture update; under *Advanced*, the *Minimum auto range*, with a reset to 5 °C
- **Camera**: the camera and its protocol; *Corrections*, a page with emissivity, distance, reflected and air temperature and humidity, which the temperatures are corrected for, with a reset to the defaults (emissivity 0.95, 1 m, 20 °C, 50 %). Xtherm cameras save the values themselves (distance in whole metres); for P2 Pro and TC001 the app keeps them. Also automatic shutter, lens shading correction and *Measure lens shading*
- **Record**: record sound (same setting as the microphone button next to VIDEO), CSV temperature log and its interval
- **Live**: live view in the browser on or off, its address, remote control, frame rate
- **More**: *Diagnostics* (raw sensor data, model options, manual calibration against a known temperature, log and raw frame export), *About* (app version, build number in brackets, and licence)

The temperature unit also applies to the browser view, the CSV log and the known temperature in *Diagnostics*; it can be switched from the browser too.

**Move clock and scale** hides the sheet and the buttons, so the picture gets the whole screen. Drag the clock or the scale; both snap to the edges and the centre. The bar at the bottom shows or hides them, **Reset** puts them back in their default places, **Cancel** drops the changes and **Done** keeps them.

**Orientation** has two separate settings:

- **Image** turns the camera picture in 90° steps to match how the camera is attached, and mirrors it.
- **Display** turns only the clock, scale, marker labels and the button icons, for holding the phone sideways, like a phone camera app. The picture stays where it is. With *Auto rotation* on (the default) they turn by themselves to stay upright however the phone is held, and so do the settings sheet, its dialogs, messages and the recording time; upside down the whole app turns. Switching *Auto rotation* off keeps the current orientation; the angles can then be picked by hand. Photos, videos and the browser get the picture the way the clock and scale read. Turning it during a video keeps the video's picture as it was and turns only the clock, scale and labels in it; turning *Image* during a video adds black bars where the picture no longer fills the frame.

### Measurement points

- **Long-press** anywhere in the image to add a point. Keep your finger down to
  place it precisely.
- **Drag** a point to move it.
- **Drag a point onto the bin** that appears at the bottom to delete it.

### Temperature log (CSV)

Enable it in *Settings › Record* and choose the interval (0.5 to 10 s).
A second row of buttons appears:

- **CSV** starts, pauses and resumes the recording.
- **Save CSV** closes the file and opens the share sheet, so you can save it to
  your files, cloud storage or send it.

Each file starts with comment lines (`#`) describing the log. Whenever
measurement points are added or moved, or the temperature unit is changed, a
line lists their positions, another names the unit, and a fresh column header
follows. Column names end in the unit: `_C`, `_F` or `_K`.

```
# points: P1=(120,80) P2=(40,150)
# temperatures in degrees Celsius, empty = no value
time,elapsed_s,hottest_C,coldest_C,centre_C,P1_C,P2_C
2026-11-06 09:40:01,3.0,26.14,23.71,24.95,24.80,25.10
```

Point positions are sensor pixels (x 0–255, y 0–191) in the camera's own,
unrotated orientation.

### Live stream and remote control

*Settings › Live › Live view in the browser* starts a web server on the phone.
The address (for example `http://192.168.178.31:8080/`) is shown with copy and
share buttons. Open it in any browser in the same Wi-Fi.

The browser view offers:

- the live image, drawn sharply at any size, with **Fit / 75 % / 50 %** size and
  **Fullscreen**
- the **temperature under the mouse pointer**
- **Table**: the temperature log beside the image, newest row on top, with an
  optional **line graph** below
- **⤓ Download**: photo and CSV download with a file name pattern (see below)

With *Allow remote control* switched on, the browser can also trigger the shutter, take photos, record video, start, pause and close CSV logs, change settings and work with measurement points (long-press or double-click to add, drag to move, drag onto the bin to delete). Everything is saved on the phone.

The browser's **Settings** panel has the same tabs as the phone's settings sheet: *Look*, *Scale*, *Camera* and *Record*, each with the same settings as on the phone, including the corrections, measuring and removing the lens shading correction, and recording sound. Moving the clock and scale and the display orientation are only on the phone, since they are about holding and touching it; *Live* and *More* stay on the phone too.

*Stream frame rate* (5 to 25 fps) limits the network load.

> **Privacy:** the stream has no password. Anyone in the same network who
> knows the address can watch, and with remote control enabled also control
> the camera. Switch the stream off on networks you do not trust.

#### File name patterns

In the browser's download panel you can enter a pattern such as
`Measurement_with_fan_`. With *Append date and time* on, the current date and
time are added, for example `Measurement_with_fan_2026-11-06_14-30-05.png`. A
preview line shows the resulting name. The **?** button lists all placeholders:

| Placeholder | Example |
|---|---|
| `{date}` `{time}` `{datetime}` | `2026-11-06`, `14-30-05`, `2026-11-06_14-30-05` |
| `{yyyy}` `{yy}` `{MM}` `{dd}` `{HH}` `{mm}` `{ss}` | date and time parts |
| `{n}`, `{n:3}` | running number, optionally zero-padded (`007`) |
| `{max}` `{min}` `{centre}` | temperatures with unit letter, e.g. `41.2C`, `106.2F` |
| `{p1}` `{p2}` … | temperature of a measurement point |
| `{palette}` | colour palette name |

### Lens shading correction

The lens and its housing make the edges of the picture read warmer than the
centre (typically 2–3 °C). To correct this once per camera:

1. Point the camera at a surface that has the same temperature everywhere: a
   plain wall, a closed door, or a sheet of paper a few centimetres in front of
   the lens (blurry is fine).
2. *Settings › Camera › Measure lens shading*, hold still for about three seconds.

The centre readings stay as they are; the rest of the image is evened out to
match. The size of the effect depends a little on how warm the camera is
compared to the scene, so very hot or cold scenes are corrected approximately.

### Accuracy

- Temperatures assume an emissivity of 0.95, which suits most matte, painted
  or organic surfaces. Bare and polished metal reads far too cold.
- Readings matched the vendor app within about 2 °C on a mug of hot water and
  within about 1.5 °C on a room-temperature wall.
- Give the camera a few minutes after plugging in before taking measurements
  that matter.

### Troubleshooting

| Problem | Fix |
|---|---|
| "Plug in the camera" although it is plugged in | Tap *Connect*; check that camera and USB access were allowed. Close the vendor app; only one app can use the camera. |
| Image striped or noisy | Tap **Shutter**. |
| Readings drift after plugging in | Normal during warm-up; the automatic shutter catches up. |
| Browser shows "Connection lost" | Phone and computer must be in the same Wi-Fi; keep the app in the foreground. |

## For developers

- [Architecture](docs/architecture.md): code layout, data flow, where to
  change things
- [Development](docs/development.md): building, release signing, versioning and releases, debugging
  on the phone
- [How the cameras work](docs/cameras.md): frame formats, commands,
  temperature model
- [Web viewer protocol](docs/web-protocol.md)

## Credits

- Frame layout, commands and the radiometric model are ported from
  [IR-Py-Thermal](https://github.com/diminDDL/IR-Py-Thermal) (GPL-3.0).
- The Tiny1-C stream layout and vendor commands follow
  [P2Pro-Viewer](https://github.com/LeoDJ/P2Pro-Viewer) and
  [PyThermalCamera](https://github.com/leswright1977/PyThermalCamera).
- V2 findings from [t2s-thermal-macos](https://github.com/dzaczek/t2s-thermal-macos)
  and [Dmytro Engineering](https://dmytroengineering.com/content/projects/t2s-plus-thermal-camera-hacking).
- USB access through a modified copy of
  [flutter_ffi_uvc](https://github.com/cornpip/flutter_ffi_uvc) (BSD-3-Clause),
  see `packages/flutter_ffi_uvc/FORK.md`.

## Licence

GNU General Public License v3.0, see [LICENSE](LICENSE). The vendored
flutter_ffi_uvc plugin keeps its BSD-3-Clause licence.

InfiRay, Xinfrared and Xtherm are trademarks of their respective owners. This
project is not affiliated with them.
