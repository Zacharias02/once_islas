# Game architecture - plan

## Files
```
lib/
  main.dart                      UI, input, HUD, map, loading screen
  audio/                         engine + audio_backend_{io,web}.dart
  boat/                          vinta_controller.dart, vinta_wake_splash.dart
  camera/                        drone_camera_controller.dart, cinematic_montage_controller.dart
  input_player/                  player_controller.dart (Dash)
  ocean/                         wave_field.dart (CPU mirror of the ocean shader)
  world/                         island_world.dart (coordinator), island_terrain.dart,
                                 ambient_wildlife.dart, dash_ground_effects.dart,
                                 banner_plane*.dart, raw_mesh.dart, sand_castle_geometry.dart (unused)
assets/ materials/*.fmat  models/*.glb  textures/  audio/
hook/build.dart                  compiles scenes and shaders for flutter_scene
tool/                            offline generators and preview renderers
```

## Decisions
- `flutter_scene` runs on Impeller on native platforms and its own WebGL2 backend on the web.
- Models and sky/ocean/terrain materials are loaded once at start-up; everything else is built in code.
- Static props use cached shadows (`shadowStatic`); moving things do not cast shadows.
- The UI never owns game state; it asks `IslandWorld`.
- `sand_castle_geometry.dart` and `tool/preview_sand_castle.dart` are kept but not used in the game.
