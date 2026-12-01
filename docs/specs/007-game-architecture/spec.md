# Game architecture - spec

## Goal
A single-player, real-time 3D exploration game built on Flutter and `flutter_scene`, with one world
coordinator, small focused controllers, and platform-specific code kept behind small interfaces.

## Game modes (`DemoPhase`)
| Phase | What happens |
| --- | --- |
| `walking` | Dash is on foot. Keyboard or touch moves him; the third-person camera follows. |
| `sailing` | Dash stands at the helm of a vinta; the sailing camera follows the boat. |
| `drone` | Aerial tour or free flight. Only drone keys work. |
| `montage` | Scripted 12-shot film sequence. Only `Esc` works. |
| `ended` | Summary state after the last island; the map continues play. |

Switches: `E` boards or leaves a boat, `V` enters or leaves the drone, `K` starts the montage,
`Esc` leaves drone and montage. Leaving drone or montage returns to the mode you came from.

## Layers
1. **UI** (`lib/main.dart`): HUD, key and pointer input, map, help panel, loading screen. It reads state from the world and calls its methods.
2. **World coordinator** (`IslandWorld`, a `ChangeNotifier`): owns the scene, the phase, time of day, discoveries, boarding and collisions, and runs every frame.
3. **Controllers**: Dash (`PlayerController`), boats (`VintaController`), drone camera, montage director.
4. **World content**: terrain and islands, ocean, ambient life (fleet vintas, birds, palms), ground effects, banner planes.
5. **Audio**: engine plus one backend file per platform.

## Per-frame order (`IslandWorld.tick`)
1. Advance elapsed time and the sunset/daylight blend.
2. Update ambient life (fleet, birds, palms) and the banner planes.
3. Run the controller for the current phase (Dash, boat, drone or montage).
4. Keep the active vessel in sync, then resolve vessel collisions.
5. Push ocean wake uniforms, ground effects and Dash's contact with the shore.
6. Notify the UI only when something it shows has changed.

## Rules
- The terrain height function is the single source of truth for walking, boats, the map and the horizon.
- Controllers never talk to each other directly; the world coordinates them.
- Platform differences live in `*_io.dart` / `*_web.dart` pairs.

## How to validate
**Automated**
- `flutter analyze` must report no errors.
- `flutter test` runs the unit tests for terrain, waves, Dash and boats.

**Manual**
1. Walk, then press `E` at a boat: the phase changes to sailing, and `E` again returns to walking.
2. Press `V`, then `Esc`: you return to the mode you were in. Do the same with `K`.
3. Watch the HUD while moving: it updates smoothly and the frame rate stays near 60 fps.
4. Check the structure: controllers never import each other, and platform code stays in `*_io.dart` / `*_web.dart` files.
