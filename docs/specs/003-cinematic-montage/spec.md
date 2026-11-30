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
