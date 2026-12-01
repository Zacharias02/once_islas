# Cinematic montage - spec

## Goal
A 12-shot film sequence (about 108 s) that shows the archipelago, Dash, the planes and the vinta.

## Shots
| # | Shot | Kind | s |
| - | --- | --- | - |
| 1 | Sallangan aerial descent (orbit) | path | 9 |
| 2 | Dash walks the shore, horizon behind (side) | dashWalk | 7 |
| 3 | Dash walks away along the shore (rear) | dashWalk | 7 |
| 4 | Banner plane crosses the sky (ground pan) | plane | 9 |
| 5 | Chase camera circles the banner plane | plane | 8.5 |
| 6 | Straight-down drone rise over the beach | path (top-down) | 9 |
| 7 | Bisaya-Bisaya cliffs, rising orbit | path | 7.5 |
| 8 | Lambang-Lambang sand bridge orbit | path | 7 |
| 9 | Sailing, low camera ahead of the bow | sailing | 8.5 |
| 10 | Sailing, side view rising away | sailing | 8.5 |
| 11 | Daylight to sunset, Dash watches the sun go down | dashSunset | 17 |
| 12 | Dusk pull-back crane | path | 10 |

## Behaviour
- Dash is already walking on the first frame of the walking shots.
- The sunset shot slows the day-to-sunset blend to 12 s and keeps Dash low in frame with the sun above him.
- Each loop restarts in bright daylight.
- Only `Esc` works; it fades to black. On exit Dash, the vinta, the planes, the camera direction and the time of day are restored.
- All text and controls are hidden except the demo footer and "Press Esc to exit".

## How to validate
**Manual**
1. Press `K`: a 12-shot film starts with letterbox bars. Only the demo footer and "Press Esc to exit" are visible.
2. Press other keys (`W`, `E`, `M`, `T`, `V`): nothing happens.
3. In the two walking shots Dash is already walking on the first frame, not idle.
4. In the sunset shot the sun slowly goes down over about 12 s and Dash stays low in frame.
5. The full run takes about 108 s. When it loops, the first shot is in bright daylight again.
6. Press `Esc` at any moment: the screen fades to black over 0.7 s. Afterwards Dash, the vinta, the planes, the camera direction and the time of day are back as they were.
7. Start the montage while sailing and while in drone view, then exit: you return to the mode you came from.
