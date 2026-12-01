# Flutter Scene APIs and skills - spec

## Goal
One place that says which `flutter_scene` (0.24.3) APIs the game uses, what each is used for, and the
know-how needed to work with them. Use it before adding rendering, animation or audio code.

## Imports
- `package:flutter_scene/scene.dart` - scene graph, rendering, materials, lights, animation.
- `package:flutter_scene/audio.dart` - `AudioEngine` and `ClipAudioSource`.
- `package:flutter_scene/build_hooks.dart` - used only in `hook/build.dart`.

## APIs in use
| Area | APIs | Where | Used for |
| --- | --- | --- | --- |
| Scene and view | `Scene`, `SceneView`, `Scene.preload(physicalMaterials: true)` | `lib/main.dart`, `IslandWorld.initialize` | The 3D scene shown in the Flutter widget tree; shaders are compiled before the first frame. The loading screen has its own small `Scene`. |
| Scene graph | `Node`, `Mesh` | everywhere in `lib/world`, `lib/boat` | Every object is a node: islands, props, boats, Dash, planes, effects. |
| Loading models | `loadScene('assets/models/x.glb')` | `IslandWorld._loadModelNode`, `lib/main.dart` | `.glb` files are imported at build time and loaded by source path. |
| Procedural geometry | `MeshData.build`, `MeshGeometry.fromMeshData`, `GeometryStorage.updatable` | `island_terrain.dart`, `banner_plane.dart`, `dash_ground_effects.dart`, `raw_mesh.dart` | Terrain, rocks, grass, mountains, planes, banner cloth, footprints, splashes. The banner cloth is `updatable` and rewritten every frame. |
| Materials | `PhysicallyBasedMaterial` | most meshes | Standard lit surfaces (sand, wood, cloth, plane parts). |
| Custom shaders | `loadFmatMaterial`, `loadFmatSky`, `material.parameters.setFloat / setVec3` | `assets/materials/*.fmat`, `IslandWorld` | `ocean.fmat` (waves, foam, caustics, wakes), `island_terrain.fmat` (sand and grass blend), `sky.fmat` (sky and sun). Uniforms such as `u_daylight`, `u_time`, `u_sun_dir` are set from Dart. |
| Sky and light | `Skybox`, `SkyEnvironment`, `PhysicalSkySource`, `SunLight` | `IslandWorld.initialize`, time-of-day code | Sky dome, image-based lighting, and the sun with 4 shadow cascades (2048 map, 140 m). |
| Post and exposure | `EnvironmentSettings`, `ToneMappingMode.aces`, `scene.exposure`, `scene.environmentIntensity` | `IslandWorld` | ACES tone mapping, vignette; exposure and ambient level for day and sunset. |
| Shadows | `shadowStatic`, `ShadowCastingMode.off`, `cacheStaticShadows` | terrain, props, effects | Static world shadows are cached; small effects do not cast shadows. |
| Cameras | `Camera`, `PerspectiveCamera` | `lib/camera/*`, `lib/main.dart` | Third-person, sailing, drone, montage and loading-screen cameras. |
| Animation | `node.createAnimationClip`, `AnimationClip.weight`, playback speed and time | `lib/input_player/player_controller.dart` | Dash's `Idle`, `Walk`, `Run`, `JumpStart`, `Jump`, `JumpLand`, `Blink` clips, blended by weight. |
| Audio | `AudioEngine`, `ClipAudioSource` | `IslandWorld`, `lib/audio/*` | Ambience and music loops (see `006-audio`). |
| Build hook | `buildScenes`, `buildMaterials` | `hook/build.dart` | Converts `.glb` and `.fmat` files into `flutter_scene_generated/`. |

## Skills (know-how)
- **Add a model:** put a `.glb` in `assets/models/`, run the app (the build hook converts it), then `loadScene('assets/models/name.glb')` and add the node to the scene.
- **Add a shader:** write a `.fmat` in `assets/materials/`, load it with `loadFmatMaterial`, and drive it with `parameters.setFloat` / `setVec3` each frame.
- **Build geometry in code:** fill vertex arrays with `RawMesh` (`lib/world/raw_mesh.dart`), convert with `MeshData.build`, wrap in `MeshGeometry.fromMeshData`. Use `GeometryStorage.updatable` only for meshes that change every frame.
- **Animate a skinned model:** create one `AnimationClip` per clip with `node.createAnimationClip`, keep them all playing, and control them only through `weight` and speed.
- **Change lighting:** set `scene.exposure` and `scene.environmentIntensity`. Do not assign a new `EnvironmentSettings` after start-up: it wipes the skybox and sun settings.
- **Keep shadows cheap:** mark world meshes `shadowStatic = true` and effects `ShadowCastingMode.off`.
- **Handedness:** forward at yaw 0 is -Z and screen-right is -X. Mirrored text on cloth means the UV order of its two layers is wrong.
- **Never put the camera inside a big mesh:** the engine cannot raise the near plane then, and distant surfaces may flicker. Split large meshes (the horizon mountains are 12 sectors for this reason) and use `Scene.skybox` for the sky.
- **Web:** the WebGL2 backend uses the `opengl_es` shader bundles. Compiling shaders on first draw is slow, which is why the loading screen waits 8 s on web.

## Rules
- Every `flutter_scene` call stays in `lib/` (rendering, world, camera, controllers); the UI only reads state from `IslandWorld`.
- New shaders and models go through the build hook; nothing is hand-copied into `flutter_scene_generated/`.
- Pin the package version in `pubspec.yaml`; check the changelog before upgrading, since the API is still changing.

## How to validate
**Automated**
- `flutter analyze` reports no errors after any change to these APIs.
- `flutter test` covers the models, terrain, waves and controllers that use them.

**Manual**
1. Run the game: it loads without console errors, and the sky, ocean, islands, Dash and boats all draw.
2. New model: it appears in the scene at the right size, facing the right way, with a shadow if it should have one.
3. New shader: change a uniform in code and the result changes on screen.
4. Lighting: press `T` and confirm the sky, sun, ocean and shadows all change together, and the horizon stays visible.
5. Move the camera close to the ground and around the horizon: no flicker and no console warning about the near plane.
6. Web: run `scripts/run_web.sh` and confirm the game loads past the loading screen.
