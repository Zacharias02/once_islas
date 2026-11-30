# Project principles

These apply to every change, whatever tool or editor is used.

1. **One codebase, many platforms.** Game logic lives in `lib/` and never depends on a
   platform. Anything platform-specific (audio output, file access) sits behind a small
   interface with one file per platform, e.g. `lib/audio/audio_backend_io.dart` and
   `lib/audio/audio_backend_web.dart`.
2. **Specs first.** A feature has a folder in `docs/specs/` with `spec.md` (what and why),
   `plan.md` (how) and `tasks.md` (checklist). Update the spec in the same change as the code.
3. **Procedural over imported.** Islands, ocean, sky, planes and the sand textures are
   generated in code or `.fmat` shaders. New binary assets need a note in `CREDITS.md`.
4. **Keep it playable.** A change is not done until the game starts, the loading screen
   fades into the world, and the touched feature has been looked at on screen.
5. **No hidden state.** Temporary debug hooks (for example a `--dart-define` that auto-starts
   the montage) are removed before finishing.
6. **Match the toolchain.** Use one Flutter version per session and run `flutter pub get`
   with that same version before building (see `docs/platforms.md`).
7. **Credits and licences.** Every asset and reference is listed in `CREDITS.md`.
