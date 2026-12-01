# Once Islas — Flutter 3D Game Open-World Explorer using Flutter Scene

> ⚠️ For the best experience, play this on desktop or computer browsers , not on your phone. This is not yet optimized for mobile.
>
> 🎮 Click here to play the game: **[Once Islas Wasm Demo](https://onceislaswasm.vercel.app/)**

A 3D island exploration game inspired by Once Islas in Zamboanga City, Philippines. Walk the beaches as Dash, sail a traditional *vinta* boat, and fly a drone over the archipelago. Built with Flutter, [`flutter_scene`](https://pub.dev/packages/flutter_scene) and Gemini 4.

> 🎤 **Presented at Google DevFest ZamPen 2026**
> [*"Building Games with Flutter Scene and Gemini 4"*](https://argon-flutter-scene-deck.vercel.app/) - the demo game behind the talk. [View the slides](https://argon-flutter-scene-deck.vercel.app/).

<p align="center">
  <img src="media/screenshot.png" alt="Once Islas gameplay: Dash on Sallangan island with a banner plane overhead" width="800">
</p>

| | |
| --- | --- |
| ![Dash walking the shore with the horizon behind him](media/screenshot-beach.jpg) | ![Dash sailing a vinta](media/screenshot-sailing.jpg) |
| ![Sunset with a banner plane overhead](media/screenshot-sunset.jpg) | ![Straight-down aerial view of an island](media/screenshot-aerial.jpg) |

---

## Highlights & Features

- **All 11 Real Islands of Once Islas**: Explore **Sallangan**, **Simaddang**, **Buh-Buh**, **Baung-Baung**, **Bisaya-Bisaya**, **Lambang-Lambang**, **Baguias**, **Kabugan**, **Panganak**, **Sirommon**, and **Lampinigin** across a `1,320 m × 1,180 m` open world with crescent white-sandbar tombolos, wave-cut ochre rock terraces, sea stacks, wooden jetties, 14 nipa cottages, and 63+ wind-swaying coconut palm trees.
- **3rd-Person Dash Character with GLB Skeletal Animations**:
  - Smooth blending between `Idle`, `Walk` (`2.4 m/s` relaxed island stroll), `Run` (`5.2 m/s` sprint via `Shift` or `R`), `JumpStart` $\rightarrow$ `Jump` $\rightarrow$ `JumpLand` (`Spacebar`), and `Blink`.
  - Exact barycentric GPU triangle height & slope normal alignment so Dash's feet always sit flush on sloped beaches, sandbars, and hills, with sliding obstacle collision against trees, rocks, and nipa houses.
- **Interactive Beach Marine Life & Ground Effects**:
  - **3-Toed Webbed Sand Footprints** left behind as Dash walks, runs, or lands on sandy beaches.
  - **Shallow Shore Water Splashes & Concentric Ripples** (`3D` expanding rings + jumping water droplets + ocean shader wading ripples) when stepping in shallow water.
  - **3D 5-Armed Tropical Starfishes** (Coral-Orange & Tropical Blue Linckia) resting flush along the sandy shorelines.
  - **Animated Crawling Beach Crabs** with waving front pincer claws and alternating tripod walking legs scuttling sideways across the sand.
- **Poseidon-Inspired 16-Wave 3-Cascade Gerstner Ocean (`ocean.fmat`)**:
  - Real-time seabed refraction, dual-layer underwater solar caustics, Jacobian whitecap crest foam, shoreline breaking surf, and domain-warped **Kelvin V-trail wakes** for the player's vinta and all **10 autonomous fleet vintas**.
- **Dynamic Sunset $\leftrightarrow$ Summer Daylight Transition (`T` Key)**:
  - The game starts in daylight.
  - Smooth 2.4-second animated transition across the 360° procedural sky (`sky.fmat`), rising/setting sun disk, minimal daylight sunrays, seam-free 3D FBM cumulus clouds, time-sliced `SkyEnvironment` IBL, cascaded `SunLight` shadows, ocean, and terrain.
- **Aerial Drone Camera with UAV Telemetry HUD (`V` Key)**:
  - Switch between an **Autonomous 11-Islands Catmull-Rom Spline Auto-Tour** and **Manual 6-DOF Quadcopter Free-Flight** (`P`), complete with a realistic drone viewfinder HUD (tilting artificial horizon, pitch/roll ladder, scrolling 360° compass tape, airspeed & altitude tapes, `REC` timecode, and live Zamboanga GPS coordinates).
- **Cinematic Montage (`K` Key)**:
  - A 12-shot, roughly 108 s film sequence with widescreen letterbox bars: descending aerial orbits, Dash strolling the shore with the horizon behind him, the Google-coloured banner planes crossing the sky, a straight-down drone rise, Dash sailing a vinta, and a daylight-to-sunset finale where Dash relaxes and watches the sun go down. `Esc` exits with a fade to black.
- **Banner Planes**:
  - Three planes tow cloth banners reading *Google DevFest ZamPen 2026* in Google colours, flying circuits above the archipelago.
- **Vintas You Can Board**:
  - Walk up to any vinta and press `E` within 7 m to board and sail it; `E` again near shore to leave. Vintas collide with each other and with the islands, and several are moored at different islands.
- **Island Map & Radar**:
  - A radar card in the HUD and a full-screen *Once Islas Archipelago Map* (`M`) showing the island shapes.
- **Audio (`package:flutter_scene/audio.dart`)**:
  - Ocean waves and coastal birds (`assets/audio/once_islas_ambience.wav`) plus a looping background music track (`assets/audio/once_islas_bgm.wav`) with a 2 s crossfade, kept quieter than the waves. `U` mutes and unmutes.
- **Platforms**:
  - macOS works and Web (Chrome) partly works. iOS and Android are not supported. See [`docs/platforms.md`](docs/platforms.md).

---

## Documentation & Specifications

- **[`docs/specs/`](docs/specs/README.md)** - one folder per feature (`spec.md`, `plan.md`, `tasks.md`): world, Dash and vinta, cinematic montage, banner planes, HUD and menus, audio, game architecture, controls, animations, Flutter Scene APIs.
- **[`docs/principles.md`](docs/principles.md)** - rules for every change.
- **[`docs/walkthrough.md`](docs/walkthrough.md)** - a short tour of the game.
- **[`docs/platforms.md`](docs/platforms.md)** - what runs where, and the Flutter version note.
- **[`CREDITS.md`](CREDITS.md)** - asset and reference attributions.

---

## Running the Project

Requires **Flutter `3.50.1`** (Dart `^3.13.7`, with Flutter GPU / Impeller enabled). The version is pinned in `.fvmrc`, so `fvm use` picks it up. Press `H` in the game to see every control.

```bash
scripts/run_macos.sh
```

```bash
scripts/run_web.sh
```

The scripts run `flutter pub get` with the SDK you are about to use, which avoids a build break when two Flutter versions are installed. Set `FLUTTER=/path/to/flutter` to choose one. You can also run `flutter run -d macos` directly.

---

## Credits

Built with Flutter, [flutter_scene](https://pub.dev/packages/flutter_scene), Antigravity and Gemini 4.

This demo was inspired by ["Vibe coding an ocean in Flutter with Google Antigravity | Flutter Scene early demo"](https://www.youtube.com/watch?v=ZOFPpvr2t4A) by [bdero](https://www.youtube.com/@bdero). See [`CREDITS.md`](CREDITS.md) for asset attributions.
