# World and islands - spec

## Goal
A 1,320 m x 1,180 m tropical archipelago of 11 islands that looks right in daylight and at sunset.

## Behaviour
- **Islands:** Sallangan, Simaddang, Buh-Buh, Baung-Baung, Bisaya-Bisaya, Lambang-Lambang,
  Baguias, Kabugan, Panganak, Sirommon, Lampinigin. Centres, radii and landing points are in
  `lib/world/island_terrain.dart` (`IslandTerrain.islas`).
- **Terrain:** one analytic height field (`sampleTerrain`) drives the mesh, walking, boat
  collision and the map. Walkable ground is `height >= -0.08 m`, so Dash stays on wet sand and
  never wades out over the sea.
- **Piers:** two wooden jetties (Sallangan and Sirommon). `IslandTerrain.jetties` lists them; the deck is at `y = 1.015`.
- **Ocean:** 16-wave Gerstner shader (`ocean.fmat`) with a CPU mirror (`WaveField`) for boats.
- **Time of day:** the game starts in daylight. `T` blends to sunset over 2.4 s (12 s inside the montage).
  Daylight uses exposure 0.95, environment intensity 0.62, sun intensity 3.1, shadow ambient 0.42, bloom off.
- **Horizon mountains:** one ring split into 12 sectors so the camera is never inside one mesh.

## How to validate
**Automated** (`flutter test`)
- The `IslandTerrain` test checks island placement and the jetty.
- The `WaveField` test checks wave height, normal and Jacobian against the shader's maths.

**Manual** (run the game: `scripts/run_macos.sh`)
1. The game opens in daylight, not sunset.
2. Open the map (`M`): all 11 islands are listed and each one's "Walk" travel puts Dash on its landing point.
3. Walk along a beach into the water: Dash stops on wet sand and never wades out over the sea.
4. Walk onto the Sallangan and Sirommon piers: Dash stands on the deck and does not sink or float.
5. Press `T`: day blends to sunset in about 2.4 s and back again. Shadows follow the sun and the horizon stays visible.
6. Look all around from a beach: the distant mountains have no gaps and no flicker.
