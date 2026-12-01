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

## How to validate
**Manual**
1. While loading, the screen is black with a small spinning vinta and "Loading Once Islas...". It stays at least 2.8 s (8 s on web), then fades out in about 0.9 s.
2. Walking: the radar is at the top right, the footer at the bottom left, and "Press H to help" at the bottom right.
3. Press `H`: the help panel lists Basic, Sailing, Drone and Others. Press `H` again: it closes.
4. Press `M` or click the radar: the map is titled "Once Islas Archipelago Map" and shows Walk, Sail and Fly travel for each island.
5. Drone view (`V`): the radar is hidden, "Press Esc to exit" shows at the bottom right, and `M`, `E`, `T`, `K`, `U` do nothing.
6. Walk next to a vinta or a new island: the "Press E" prompt and the discovery toast appear.
