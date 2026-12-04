# Settings UI prototypes

Throwaway HTML mock-ups of eight ways to show settings in thermaLab. Not part of the app build. Each concept is one HTML page; they share a fake live thermal picture and a list of every setting the app has (including the Tiny1-C and display AGC branches).

## Run

```bash
cd prototypes/settings
python3 -m http.server 8765
```

- Desktop: open http://localhost:8765/ and see each concept in a phone frame. Keys 0–7 or ← → switch concepts. The side panel can switch the camera between T2S+ and P2 Pro (which shows the Tiny1-C settings), turn the frame to landscape and reset the values.
- Phone: open http://YOUR-COMPUTER-IP:8765/ in the same Wi-Fi. The concept fills the screen; the small pill at the top switches concepts.

All concepts keep their values in one shared store (localStorage), so a setting changed in one concept is already set when you switch to the next.

## Files

- `index.html`: the switcher, with a short description and pros and cons of each concept
- `shared.js`, `shared.css`: setting list, value store, fake thermal picture (obeys palette, scale, markers, rotation, mirror, display turn, label outline, lens shading, emissivity), and the shared controls
- `c0-current.html`: today's app, for comparison
- `c1-sheet.html`: one bottom sheet with tabs replaces the edit panel and the settings page
- `c2-strip.html`: a row of value chips above the shutter, each opens one large control
- `c3-direct.html`: tap the colour bar, markers, clock or image to change them; top pills are status and settings at once
- `c4-search.html`: search all settings and actions, with the controls inline in the results and pinned favourites
- `c5-rail.html`: vertical icon rail beside the picture with flyout panels
- `c6-tiles.html`: Android-style quick tiles pulled down from the top, full settings grouped by task
- `c7-scenarios.html`: choose what you are doing; each scenario sets a bundle of settings and shows only its few knobs
