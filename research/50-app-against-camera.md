# Display AGC: the app against the camera

On the recordings listed in [40-camera-agc.md](40-camera-agc.md). *Default* is the app's display AGC as it was when they were made; *Old* is the app before this branch, replayed.

## How the app (*Default*) compares

- Widening is close: 0.36–0.6 s to 63 % against the camera's 0.1–0.4 s. The spring adds about 0.2 s before anything moves, while the camera starts within a frame.
- Narrowing is far too slow: 3.4 s to 63 % and 6 s to settle, against the camera's 0.6 s. For several seconds after the mug or ice pack leaves, the background is drawn very dark or very bright (fixed spots at 144 right after the ice pack against the camera's 59).
- The 2.2 °C minimum span stretches a plain wall about three times as much as the camera does, so flat scenes look bright, contrasty and noisy (fixed spots around 110–135 against the camera's 50).
- The headroom (8 % plus 0.3 °C) makes the bar about 2.6–2.8 °C wider than the scene at each end.
- While the bar still drifts inwards, its printed numbers change in up to 90 % of frames, even though the scene is still. Once settled the app is the calmest.
- Old matched the camera's speed but ended its bar 1.6 °C below the hottest pixel, so the hottest label sat above the bar.

## Candidates replayed against the camera

Mean brightness difference to the camera over whole pictures (0–255), each frame on its own (no smoothing over time), on the camera's own temperatures:

| Candidate | handheld | mug, ice pack | handprint | ice cube | flame | pan | mean |
|---|---|---|---|---|---|---|---|
| linear, extremes ±0.3 °C, min span 2.2 °C | 23.5 | 23.3 | 43.8 | 75.4 | 49.9 | 42.7 | 43.1 |
| linear, extremes, min span 6.5 °C centred | 23.6 | 22.4 | 58.2 | 79.2 | 62.9 | 44.7 | 48.5 |
| linear, extremes, min span 6.5 °C, 20 % below | 23.6 | 22.4 | 5.3 | 19.5 | 9.9 | 20.4 | 16.8 |
| linear, 1–99 %, min span 6.5 °C, 20 % below | 25.4 | 26.5 | 5.0 | 5.1 | 8.8 | 14.2 | 14.2 |
| plateau 50 px, no contrast limit | 29.9 | 19.6 | 47.8 | 62.3 | 69.0 | 45.6 | 45.7 |
| plateau 20 px with the contrast limit, 20 % below | 22.4 | 14.7 | 5.6 | 9.1 | 13.0 | 20.4 | 14.2 |

- The minimum span with the low placement is the largest single improvement: the mean difference falls from 43 to 17. Centring the narrow scene instead makes it worse than no change.
- A percentile target helps mostly with the tiny ice cube (19.5 to 5.1), where the camera barely moves its background.
- The most faithful model (plateau with the contrast limit) is no better on average than the simple linear one. It wins on wide scenes with objects (mug and ice pack: 14.7 against 26.5) and loses on the pan.
- The span hardly matters between 5.5 and 7.5 °C (mean 14.8 to 13.9 in a second run on fewer frames); the placement does (10 % below: 22.5, 30 %: 25.5).

Earlier replay of the motion on the mug and ice pack recording (error at the five fixed spots; labels = share of frames on four still periods where the bar's printed low or high end changes):

| Motion | spot error | labels |
|---|---|---|
| app as recorded (*Default*) | 30.5 | 2 / 7 / 90 / 38 % |
| ema 0.3 s both ways, no deadband | 19.4 | 9 / 23 / 16 / 12 % |
| same with deadband 0.3 °C | 20.0 | 5 / 8 / 2 / 1 % |
| ema 0.5 s both ways | 20.0 | – |
| ema 0.3 s out, 1 s in | 22.4 | – |

## Headroom against none

- No headroom (the camera): full contrast, every brightness level shows something in the scene. But any rise clips to full white or black until the scale catches up, and with a deadband the hottest pixel can sit up to the deadband beyond the bar.
- Headroom (the app's *Default*): small rises fit without clipping and the markers sit visibly inside the bar, but the picture is flatter.
- With a percentile target headroom has little point: the target already clips the extremes on purpose, as the camera does. On narrow scenes the minimum span leaves plenty of room anyway.
