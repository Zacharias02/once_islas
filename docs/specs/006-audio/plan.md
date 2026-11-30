# Audio - plan

## Plan
- `lib/audio/once_islas_audio_engine.dart` - engine, buses, voices, crossfade loops.
- `lib/audio/audio_backend_io.dart` and `audio_backend_web.dart` - one small file per platform.
- Volumes are set where the sources are created in `lib/world/island_world.dart`.
