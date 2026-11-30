# Dash and the vinta - plan

## Plan
- `lib/input_player/player_controller.dart` - Dash movement, animation blending, `pushOut`.
- `lib/boat/vinta_controller.dart` - sailing, buoyancy, `adoptVessel`, `nudge`.
- `lib/world/ambient_wildlife.dart` - `AmbientVinta` (route, moored, controlled states).
- `lib/world/island_world.dart` - boarding, switching, vessel collisions.
- `IslandTerrain.findOpenWaterMooring` - shared mooring search.
