# Flutter Scene APIs and skills - plan

## Where the code is
- Scene set-up, lights, sky, materials, asset loading: `IslandWorld.initialize` in `lib/world/island_world.dart`.
- Widget: `SceneView` in `lib/main.dart`; separate loading-screen scene in `_LoadingSplashState`.
- Shaders: `assets/materials/ocean.fmat`, `island_terrain.fmat`, `sky.fmat`.
- Models: `assets/models/*.glb` (made by `tool/generate_assets.dart`).
- Build hook: `hook/build.dart`, output in `flutter_scene_generated/` (listed in `pubspec.yaml`).
- Procedural meshes: `lib/world/raw_mesh.dart` and the geometry files beside it.
- Software previews of meshes: `tool/preview_banner_plane.dart`.

## Decisions
- Use the package's own scene graph, lights and materials instead of custom render code; custom `.fmat` shaders only for the ocean, terrain and sky.
- Build most geometry in Dart so shapes can be changed without a 3D tool.
- Keep one `Scene` for the world; the loading screen uses a second tiny one so it can show a 3D vinta before the world is ready.
- Pin `flutter_scene` at 0.24.3 and Flutter at 3.50.1.
