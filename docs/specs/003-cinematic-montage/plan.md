# Cinematic montage - plan

## Plan
- `lib/camera/cinematic_montage_controller.dart` - shot list, orbit and path maths, top-down spin.
- `lib/world/island_world.dart` - `_beginMontageStaging`, `_enterMontageShot`, `_driveMontageShot`, `_endMontageStaging`.
- Dynamic shots are framed by the world and pushed in with `setDynamicCamera`.
- Planes are flown by `BannerPlane.setScript` during the montage.
