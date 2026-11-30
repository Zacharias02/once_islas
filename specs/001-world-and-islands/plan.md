# World and islands - plan

## Plan
- `lib/world/island_terrain.dart` - terrain, islands, colliders, piers.
- `lib/world/island_world.dart` - scene setup, atmosphere interpolation, per-frame update.
- `assets/materials/*.fmat` - sky, ocean and terrain shaders.
- Day/sunset values are interpolated in `_applyInterpolatedAtmosphere`.
