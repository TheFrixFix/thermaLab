# Architecture

Flutter app, Android only. Dart in `lib/`, a little Kotlin in `android/`,
USB through the vendored `packages/flutter_ffi_uvc` (libuvc, raw frames).

## Startup and data flow

`lib/main.dart` creates the long-lived objects and passes them down:

```
ProbeController ──frames──▶ buildScene() ──SceneData──▶ ScenePainter
 (USB, decoding,             lib/app/scene_builder.dart   screen, photo, video, stream
  markers, settings)
      │
      ├──▶ CsvLogger        temperature log
      └──▶ CaptureService   photo, video (Kotlin encoder), LiveServer (browser)
VisibleCamera + OverlayEngine   phone-camera overlay, switched off
```

Everything visible is drawn from one `SceneData`, so screen, photo, video and
stream always match. Temperatures stay in °C throughout (statistics,
settings, stream); `SceneData` carries the chosen `TemperatureUnit` and the
painter, settings sheet, diagnostics, CSV logger and browser viewer convert
when they show or write a value. Settings persist through `shared_preferences`: display
settings in `ViewSettings`, calibration in `CalibrationStore`, the automatic
shutter switch in `ShutterControl`, capture, log and stream settings in
`CaptureService` and `CsvLogger`.

### Inside `ProbeController`

The rest of the app imports only `probe_controller.dart`, which re-exports
the few types callers need (`FrameStats`, `MeasurePoint`, …).
`ProbeController` is a thin `ChangeNotifier` that owns the parts in
`lib/probe/`, forwards its public members to them and runs the two sequences
that need several parts:

```
CameraConnection ──T2sFrame──▶ ShutterControl ──▶ FrameProcessor ──▶ ui.Image
 (poll, decode)                 hides frames         counts, stats,      built in
                                while closed,        scale, markers      ProbeController
                                re-corrects
```

- Frame loop: `CameraConnection` decodes each frame and hands it to the
  controller. `ShutterControl` drops it while the shutter is closed and starts
  an automatic correction when due. `FrameProcessor` computes counts,
  statistics and markers from the shutter reference, lens shading and display
  settings; the scale moves over time by `DisplayAgc`, and `PrintedNumbers` limits how often the numbers on screen (hottest, coldest, centre, points, the scale's ends) change. For the picture it turns the counts into temperatures and smooths them with `NoiseFilter`. The controller builds the picture and tells capture and streaming that a new frame is ready.
- Connect: open the device and choose the stream (`CameraConnection`), set up
  the revision (`ShutterControl`), start the stream, load calibration
  (`CalibrationStore`), then for Xtherm cameras detect an unknown revision and
  take the first shutter reference.

The parts share model settings, the busy flag, the status line and the log
through `ProbeState`, and take each other in their constructors (connection ←
shutter ← calibration), so each file can be read on its own.
`FrameProcessor` and the revision check in `shutter_control.dart` are unit
tested: they need neither Flutter nor USB. The rest needs the camera, since
`CameraConnection` opens the native plugin when created.

## Files

| Path | Contents |
|---|---|
| `lib/t2s/` | Pure Dart, unit tested, no Flutter UI. |
| `t2s_frame.dart` | Xtherm frame layout, metadata, `CameraFamily`, `SensorProfile` |
| `temperature_model.dart` | Radiometric model, counts → °C lookup table |
| `radiometry.dart` | `SceneParameters`: emissivity and atmosphere correction shared by both camera families; for Tiny1-C a lookup table from raw value to corrected count |
| `temperature_unit.dart` | `TemperatureUnit`: °C, °F or K for display and export. The app computes, stores and streams °C and converts only where values are shown or written to CSV |
| `camera_catalog.dart` | Known USB IDs, choice of protocol and video mode |
| `t2s_commands.dart`, `tiny1c_commands.dart` | Command words of the two protocols |
| `shutter_correction.dart` | V2 software shutter (non-uniformity) correction |
| `flat_field.dart` | Lens shading correction |
| `lib/probe/` | |
| `probe_controller.dart` | **Central state**: `ProbeController`, the facade the app uses. Owns the parts below, runs connect and the frame loop, builds the picture |
| `probe_state.dart` | `ProbeState`: model settings, busy flag, status line and log, shared by the parts below so they need not know `ProbeController` |
| `camera_connection.dart` | `CameraConnection`: USB device list, opening a camera and choosing its stream, frame polling and decoding, camera commands |
| `shutter_control.dart` | `ShutterControl`: V2 shutter correction, automatic repetition as the camera drifts, hiding frames while the shutter is closed, V1/V2 detection for unknown cameras |
| `calibration_store.dart` | `CalibrationStore`: lens shading and one-point calibration per camera: measuring, loading, saving, resetting |
| `frame_processor.dart` | `FrameProcessor`: corrected counts, statistics, scale (the hottest and coldest reading smoothed by `DisplayAgc`), hottest/coldest markers. No Flutter or USB, unit tested |
| `display_agc.dart` | `AgcParams`, `ScaleSpeed`, `DisplayAgc`, `PrintedNumbers`: the parameters of the automatic scale (linear between the hottest and coldest 3×3 mean, headroom, where a scene narrower than the minimum span sits), its motion over time (exponential smoothing per end, faster growing than shrinking, deadband), and the numbers printed on screen, which change only a few times per second so they stay readable: readouts to the mean of the frames in between, the scale's ends to their latest value, and earlier when the picture's range has moved too far from them, so the printed ends stay close to the colours. Only what is drawn is held; logs and exports keep every frame's value. The user picks only a speed preset and the update rate; the other parameters are fixed, chosen from measurements. Times in seconds, so independent of the frame rate. Pure Dart, unit tested |
| `noise_filter.dart` | `NoiseFiltering`, the user's choice of noise filter level (off, light, normal; normal by default), and `NoiseFilter`: the picture's noise filter, a 3×3 sigma filter with a speckle rule on temperatures in °C. Light runs the filter once, normal twice: one 3×3 pass cannot average more than nine pixels, and a higher threshold would barely smooth more. Normal was the least noisy in testing without looking smoothed; a lower threshold looked no different from off. Only what is coloured goes through it; measured temperatures, markers, the scale, readouts and the stream's grid stay unfiltered, and the browser runs a copy of the filter on its own picture with the values the phone sends. Frames the phone drops while the previous picture is still decoding are not filtered. Works on floats so the averaged output keeps finer steps than the counts, which would otherwise show as flat patches on gentle gradients. The threshold follows a noise estimate per frame whose floor is tracked over time, so each camera gets its own (about 0.15 °C on a P2 Pro) and texture or motion do not raise it. Pure Dart, unit tested |
| `measure_point.dart` | `MeasurePoint` and `MeasurePoints`: the user's measurement points |
| `measurement_settings.dart` | `MeasurementSettings`: emissivity, surroundings and air the temperatures are corrected for, for both families. Xtherm cameras keep the values and send them with every frame, so changes are written to the camera and saved; Tiny1-C modules ignore their own, so the app keeps them and rebuilds the correction table that `CameraConnection` applies while decoding |
| `view_settings.dart` | `ViewSettings`: display settings (palette, scale, rotation, layout…) and their preferences, applied by name from the settings sheet and the web remote. Image rotation and display orientation are separate: the first turns the picture, the second only the clock, scale, labels and button icons. Photos, videos and the stream are drawn in the reading orientation, where those overlays are upright; the screen shows that drawing turned by the display orientation. The display orientation follows the phone's tilt (automatic, the default) or is chosen; switching automatic off keeps the orientation shown, so nothing turns until the user picks another. Upside down, chosen or sensed, Android turns the whole app and the viewer turns only the rest, so the picture is not turned against the phone (it shifts a little along it, since the bars above and below swap ends); sideways the app stays portrait, since a landscape layout would move and shrink the picture. A video keeps the picture of its start: a later change of display orientation turns only its overlays, and a change of image rotation is letterboxed into the video's fixed frame size |
| `snapshot_export.dart` | Diagnostics export: raw frame, shutter reference, JSON report (including the app version) and picture to the share sheet |
| `probe_page.dart` | Diagnostics screen |
| `lib/render/` | |
| `scene_painter.dart` | `SceneData`, `SceneMarker`, `ScenePainter`: draws a frame with all overlays |
| `scene_layout.dart` | Which elements show and where the movable ones sit; `ScaleStyle` and `ScaleUnit` for the look of the scale (detailed, or simple with its unit placed by choice) |
| `geometry.dart` | Rotation and mirroring of sensor coordinates, the picture's turns in the reading orientation, and the display orientation for a tilt of the phone, which holds its quarter until the tilt is clearly in another so it does not flicker near 45° |
| `palette.dart` | Colour maps |
| `sharpen.dart` | `Sharpening`, the user's choice of edge sharpening (off, light, medium, strong; medium by default), and `Sharpener`, which applies it to the brightness levels between the scale's ends and the colours, so it changes only what is drawn, never temperatures, the scale or readouts. An unsharp mask with two limits that keep it close to the measurement: no pixel goes beyond its 3×3 neighbours, so edges get steeper without false-colour rims, and differences within the sensor noise are not boosted (on the plain-counts picture the threshold is converted to counts with the temperature table). Pixels without a temperature are filled from the edge of their patch inward before filtering, so they leave no rim. It runs on every frame, so it is two passes over the picture with buffers kept between frames. The browser viewer has a copy, since it colours the temperature grid itself. Pure Dart, unit tested |
| `lib/app/` | |
| `viewer_page.dart` | Main screen: picture, gestures, toolbar and release button, the settings sheet turned like the overlays so it reads upright with the phone sideways, with an overlay of its own so slider bubbles and tooltips turn with it, and the messages (snackbars) turned the same way; sideways the recording time turns like the icons, and video mode keeps room for it so the picture does not move when recording starts; owns the open state of the settings sheet and arrange mode, in which everything but the picture is hidden so clock and scale are moved on the full-size picture |
| `settings_sheet.dart` | `SettingsSheet`: all settings in one tabbed sheet that floats over the lower part of the picture and stops above the toolbar, so opening it moves nothing and the release button stays usable. It follows the finger when its header is dragged. It listens to a controller notification that skips camera frames (corrections that arrive with frames notify it only when they change), and the viewer builds it outside its per-frame builder, so it is not rebuilt for every frame; while closed it builds no content. `Peekable` makes the sheet transparent while one of its sliders is dragged. `ArrangeBar`: the bottom bar of arrange mode |
| `sheet_tabs.dart` | `SheetTabContent`: the controls of each tab (Look, Scale, Camera, Record, Live, More) and the Corrections page inside the Camera tab |
| `measurement_sliders.dart` | Measurement parameters for every camera, with a reset; the items of the Corrections page |
| `scene_builder.dart` | `buildScene()`: controller state → `SceneData` |
| `display_turned.dart` | `DisplayTurned`: turns a dialog or page opened from the settings sheet by the display orientation, together with the screen size and insets it sees, since those are drawn above the viewer and would otherwise stay portrait |
| `auto_orientation.dart` | `AutoOrientation`: feeds the phone's tilt to the display orientation while it is set to automatic, and asks Android for reverse portrait while the phone is upside down. The app is locked to portrait, so the tilt comes from the orientation sensor through an event channel in `MainActivity.kt`; it is read only while automatic is on and the app is in front |
| `overlay_calibration_page.dart` | Overlay calibration (hidden feature) |
| `lib/capture/` | |
| `capture_service.dart` | Photo, video (with optional microphone sound), stream, remote commands from the browser; method channel `t2s_thermal/video`, which also asks for the microphone permission, only when the user switches sound on |
| `csv_logger.dart` | CSV temperature log |
| `live_server.dart` | HTTP and WebSocket server, see [web-protocol.md](web-protocol.md) |
| `lib/overlay/` | Phone-camera overlay (edges or blend, automatic alignment), switched off in `overlay_feature.dart`: too slow, and with the cameras ~10 cm apart and no depth data one calibration fits one distance only. `visible_camera.dart` (phone camera), `alignment.dart` (image matching), `overlay_engine.dart` (calibration and tracking) |
| `assets/web/index.html` | Browser viewer, one file, no external resources. Its settings panel mirrors the tabs of the phone's settings sheet |
| `android/app/src/main/kotlin/…/` | `MainActivity.kt` (video channel, microphone permission, the phone's tilt for the automatic display orientation), `VideoEncoder.kt` (H.264 from Flutter frames plus an optional AAC microphone track; both are stamped on the same monotonic clock, and the muxer holds samples back until both tracks have a format and drops sound from before the first frame) |
| `packages/flutter_ffi_uvc/` | Vendored libuvc plugin; changes listed in its `FORK.md` |
| `test/` | Unit tests, mostly for `lib/t2s/`, `lib/render/`, `frame_processor.dart`, `display_agc.dart`, `noise_filter.dart` and the revision check in `shutter_control.dart`; `t2s_fixture.dart` builds fake frames |
| `tools/make_icon.py` | Generates the app icon |

## Where to change things

- New camera model: `camera_catalog.dart`, then [cameras.md](cameras.md).
- New display setting: state, preference and settings key in `view_settings.dart` (which also makes it settable from the browser), a forwarding getter in `probe_controller.dart`, drawing in `scene_painter.dart`, control in `sheet_tabs.dart` and in `assets/web/index.html`. The browser's settings panel has the same tabs as the phone's settings sheet (minus Live and More), so put the control in the same tab on both.
- Picture noise filter: `noise_filter.dart` and its copy in `assets/web/index.html`, tests in `test/noise_filter_test.dart`; the recordings and notes behind it are on the research/display-agc branch.
- Statistics, scale, hottest/coldest markers: `frame_processor.dart`, with tests in `test/frame_processor_test.dart`. How the automatic scale moves and how often the printed numbers change: `display_agc.dart`, tests in `test/display_agc_test.dart`. The recordings, analysis tools and notes behind its fixed values are on the research/display-agc branch, not in main.
- Shutter correction or its timing: `shutter_control.dart`.
- New measurement parameter: `MeasurementParam` in `measurement_settings.dart` (with its Xtherm parameter address), its use in `radiometry.dart`, a slider in `measurement_sliders.dart`.
- Lens shading or one-point calibration: `calibration_store.dart`. Its
  preference keys hold users' calibrations; do not rename them.
- USB, stream choice, camera commands: `camera_connection.dart`; the order of
  the connect steps is in `probe_controller.dart`.
- New marker or overlay element: `SceneData` and `ScenePainter`, layout in
  `scene_layout.dart`.
- How temperatures become the picture's colours: noise filter on the temperatures, then brightness levels between the scale's ends, then sharpening, then the palette. Filtering first keeps sharpening from bringing the grain back. `FrameProcessor` filters the phone's picture and `ProbeController` does the rest; `assets/web/index.html` runs the same chain on the stream's grid itself; change both together.
- Look of markers, scale or clock: the browser viewer draws them itself
  from the frame header, so change `scene_painter.dart` and its copy in
  `assets/web/index.html` together.
- New remote command: `capture_service.dart` (handler) and
  `assets/web/index.html`; the wire format is in `live_server.dart`.
