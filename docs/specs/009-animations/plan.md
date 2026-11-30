# Animations - plan

- `lib/input_player/player_controller.dart` - `_updateAnimationWeights`, jump state, body transform.
- `lib/boat/vinta_controller.dart` - buoyancy and sailing; `lib/ocean/wave_field.dart` - wave heights.
- `lib/world/ambient_wildlife.dart` - sail and pennant meshes, palm fronds, birds, fleet motion.
- `lib/world/dash_ground_effects.dart` - footprints, ripples, droplets, crabs, starfish.
- `lib/world/banner_plane*.dart` - propeller, banking, cloth.
- `lib/camera/*` - drone and montage cameras.
- Cloth, sail and frond meshes use updatable geometry rewritten each frame.
