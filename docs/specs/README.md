# Specs

One folder per feature. Each has:

- `spec.md` - what the feature does and why
- `plan.md` - which files and decisions deliver it
- `tasks.md` - a checklist of what is done and what is open

| Folder | Feature |
| --- | --- |
| `001-world-and-islands` | Islands, terrain, ocean, day and sunset |
| `002-dash-and-vinta` | Walking, sailing, boarding, boat collisions |
| `003-cinematic-montage` | The 12-shot montage |
| `004-banner-planes` | Banner-towing planes |
| `005-hud-and-menus` | HUD, map, help panel, loading screen |
| `006-audio` | Ambience and music |
| `007-game-architecture` | Layers, game modes, frame order, file map |
| `008-controls` | Every key and mouse control, and the rules per mode |
| `009-animations` | Dash clips and blending, boats, world, planes, cameras |
| `010-flutter-scene-apis` | Flutter Scene APIs in use, and the skills to work with them |

See [`docs/principles.md`](../principles.md) for the rules that apply to all of them.

## Testing

Every `spec.md` ends with a **How to validate** section.

- Run the unit tests: `flutter test`. Run the analyser: `flutter analyze`.
- Run the game: `scripts/run_macos.sh` (or `scripts/run_web.sh`) and follow the manual steps in the spec you changed.
- Current state: 5 of 6 unit tests pass. The jetty test in `test/widget_test.dart` fails on an out-of-date limit (see `002-dash-and-vinta`).

