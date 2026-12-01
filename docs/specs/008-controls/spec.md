# Controls - spec

## Goal
Every control is discoverable from the in-game help panel (`H`) and behaves the same on every
platform. Keys that do not apply to the current mode are ignored.

## Keyboard
**Basic (on foot)**
| Key | Action |
| --- | --- |
| `W A S D` or arrows | Walk |
| `Shift` (hold) | Run |
| `R` or `Caps Lock` | Toggle run |
| `Space` | Jump |
| Mouse drag | Look around |
| `E` | Board a vinta within 7 m, or leave the boat near shore |
| `M` | Open or close the map |

**Sailing**
| Key | Action |
| --- | --- |
| `W` / `S` or up / down | Throttle |
| `A` / `D` or left / right | Steer |
| `E` | Anchor and explore, or hop onto a vinta alongside (within 12 m) |

**Drone**
| Key | Action |
| --- | --- |
| `V` | Drone camera on or off |
| `P` | Free flight or auto tour |
| `[` `]` (or `,` `.`) | Previous or next island |
| `W A S D` or arrows | Fly (free flight) |
| `Space` | Ascend |
| `C` or `Q` | Descend |
| `Shift` | Turbo |

**Others**
| Key | Action |
| --- | --- |
| `T` or `L` | Sunset or daylight |
| `K` | Cinematic montage |
| `U` | Mute all audio |
| `H` | Toggle the help panel |
| `Esc` | Close the map or help, or leave drone and montage |

## Mode rules
- **Drone:** `M`, `E`, `T`, `L`, `K`, `U` are ignored. `H` still works.
- **Montage:** only `Esc` works (it fades to black).
- **Help panel open:** every key is swallowed except `H` and `Esc`, which close it.
- **Map open:** movement keys are ignored.

## Pointer and touch
- Dragging the view looks around (also gimbal in drone mode).
- Clicking the radar opens the map; clicking "Press H to help" opens help.
- There is no on-screen D-pad; the game is keyboard and mouse only.

## How to validate
**Manual** (check each row of the key tables in the game)
1. Open the help panel (`H`): its list matches the tables above.
2. On foot: test `W A S D`, arrows, `Shift`, `R`, `Caps Lock`, `Space`, mouse drag, `E` and `M`.
3. Sailing: test throttle, steer, `E` to anchor and `E` to hop to another vinta.
4. Drone: test `V`, `P`, `[` `]`, `,` `.`, fly keys, `Space`, `C`, `Q` and `Shift`.
5. Others: test `T`, `L`, `K`, `U`, `H` and `Esc`.
6. Mode rules: in drone view `M E T L K U` are ignored; in the montage only `Esc` works; with the help panel open only `H` and `Esc` work; with the map open movement keys are ignored.
7. Click the radar to open the map and click "Press H to help" to open help.
