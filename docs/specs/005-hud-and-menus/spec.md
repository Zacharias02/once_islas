# HUD and menus - spec

## Goal
A clean HUD, a readable map, and a loading screen that fits the game.

## Behaviour
- **HUD:** radar card (top right, hidden in drone and montage views), discovery toast, "Press E" prompt, demo footer (bottom left), "Press H to help" (bottom right; "Press Esc to exit" in drone view).
- **Help panel (`H`):** controls grouped as Basic, Sailing, Drone, Others.
- **Map (`M`):** title "Once Islas Archipelago Map"; chart, island details and Walk / Sail / Fly travel.
- **Drone view:** only drone keys plus `V`, `Esc` and `H` work; `M`, `E`, `T`, `K`, `U` are ignored.
- **Loading screen:** black, a small orbiting 3D vinta (`vinta.glb`) and "Loading Once Islas...". Stays at least 2.8 s (8 s on web), then fades out over 0.9 s onto the running world.
- **Touch:** the on-screen D-pad is on by default on iOS and Android.
