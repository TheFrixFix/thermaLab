# Settings UI prototypes

Throwaway HTML mock-ups of ways to show settings in thermaLab. Round 1 compared eight different approaches; round 2 refines the favourite, one bottom sheet (option 1), in six variants. The chosen design is 1f; see `CONCLUSIONS.md`. Not part of the app build. Each concept is one HTML page; they share a fake live thermal picture and a list of every setting the app has (including the Tiny1-C and display AGC branches).

## Run

```bash
cd prototypes/settings
python3 -m http.server 8765
```

- Desktop: open http://localhost:8765/ and see each concept in a phone frame. Keys 0–9 or ← → switch concepts. The side panel can switch the camera between T2S+ and P2 Pro (which shows the Tiny1-C settings), turn the frame to landscape and reset the values.
- Phone: open http://YOUR-COMPUTER-IP:8765/ in the same Wi-Fi. The concept fills the screen; the small pill at the top switches concepts.

All concepts keep their values in one shared store (localStorage), so a setting changed in one concept is already set when you switch to the next.

## Files

- `index.html`: the switcher, with a short description and pros and cons of each concept
- `shared.js`, `shared.css`: setting list, value store, fake thermal picture (obeys palette, scale, markers, rotation, mirror, display turn, label outline, lens shading, emissivity), and the shared controls. The picture has two orientation models: today's (image and overlay turn together) and the split one used in round 2 (image rotation turns only the image, display orientation turns only clock, colour bar and labels).
- `sheet.js`, `sheet.css`: shared by the round-2 variants: the content of each tab, arrange mode (sheet and toolbar hide, the picture gets full size, clock and colour bar are dragged with snapping), and button icons that turn with the display orientation
- `c0-current.html`: today's app, for comparison
- `c1-sheet.html`: one bottom sheet with tabs replaces the edit panel and the settings page (round 1 version, kept for comparison)
- `c1a-tabs.html`: round 2, the same tabbed sheet with the new details
- `c1b-scroll.html`: round 2, one long scrolling sheet with section chips that jump and follow the scroll position
- `c1c-peek.html`: round 2, a row of current values stays above the shutter and opens the matching tab
- `c1d-side.html`: round 2, the open sheet replaces the toolbar and has vertical tabs on the left
- `c1e-overlay.html`: round 2, the sheet floats over the screen so the picture keeps its size; dragging a slider makes the rest of the sheet transparent
- `c1f-float.html`: round 2, like 1e but the sheet stops above the toolbar and the picture does not move; the mic button stays on the PHOTO / VIDEO row
- `c2-strip.html`: a row of value chips above the shutter, each opens one large control
- `c3-direct.html`: tap the colour bar, markers, clock or image to change them; top pills are status and settings at once
- `c4-search.html`: search all settings and actions, with the controls inline in the results and pinned favourites
- `c5-rail.html`: vertical icon rail beside the picture with flyout panels
- `c6-tiles.html`: Android-style quick tiles pulled down from the top, full settings grouped by task
- `c7-scenarios.html`: choose what you are doing; each scenario sets a bundle of settings and shows only its few knobs
