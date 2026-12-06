# Conclusions

What the settings prototypes on this branch decided. The pages themselves are described in `README.md`.

## Chosen design: 1f, floating sheet over a fixed picture

`c1f-float.html` is the design to build. One tabbed sheet replaces both the edit panel and the settings page.

- **One sheet for all settings.** The Adjust button in the toolbar opens and closes it. It has six tabs: Look, Scale, Measure, Record, Live, More.
- **The picture never moves or shrinks.** The sheet floats over the lower part of the picture, about 40% of the screen, and a drag on the handle makes it taller. It stops above the toolbar, so PHOTO / VIDEO, the mic and the release button stay usable while it is open.
- **Peek-through.** While a slider is dragged, the rest of the sheet turns transparent so the full effect is visible on the picture.
- **Tap the picture to close the sheet.**

## Details decided along the way

- **Arranging the clock and colour bar uses the full-size picture.** "Move clock and colour bar" in the Look tab hides the sheet, toolbar and top bar. The clock and colour bar are then dragged, with snapping to the edges and centre and guide lines. Done brings the sheet back.
- **Image rotation and display orientation are separate settings.** Image rotation (with Mirror) turns only the camera picture. Display orientation turns only the interface on top of it: clock, colour bar, marker labels and button icons. The two sit as side-by-side cards in the Look tab.
- **The streaming tab is called Live**, matching the name of the function; its switch reads "Live view in the browser".
- **The mic stays on the main screen.** In video mode, a mic button sits at the right end of the PHOTO / VIDEO row, as in today's app. While recording, that row shows the timer and the mic state. Record sound is also in the Record tab, and both show the same setting.

## Options not chosen

- **Option 1 as first drawn:** the picture shrank above the sheet, and image and display orientation were one setting.
- **1a (tabs, refined):** the picture still shrinks while the sheet is open.
- **1b (one scroll):** a long list in a half-height sheet makes it easy to lose your place.
- **1c (peek row):** the row of values costs screen space all the time.
- **1d (side tabs):** the content column is narrower, and the release button moves.
- **1e (floating sheet over the toolbar):** the picture slides up, and the toolbar is hidden while the sheet is open.
- **Round 1 concepts** (strip, touch the thing, search, side rail, quick tiles, scenarios): dropped in favour of the one sheet.

## Still open

- **Where the clock and colour bar go after a turn.** Their positions are stored as fractions of the screen, so after a change of display orientation they land in the matching spot of the turned layout. The alternative is to remember one layout for portrait and one for landscape.
- **Automatic display orientation.** The prototype only lets you set the display orientation by hand. An automatic mode would follow how the phone is held.
- **Sheet height in portrait.** At 40% the sheet still covers about the bottom third of a portrait picture. Check this on a real phone.
