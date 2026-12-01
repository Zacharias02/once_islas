# Dash and the vinta - spec

## Goal
Walk as Dash, sail vintas, and move between boats without getting stuck.

## Behaviour
- **Dash:** walk 2.4 m/s, run 5.2 m/s, jump. Third-person camera follows a smoothed ground height with no walk-bob.
- **Boarding:** any vinta (moored or sailing) within 7 m of its hull can be boarded with `E`.
  While sailing, another vinta within 12 m offers "Hop onto the nearby Vinta".
- **Boats:** the player's boat and ten fleet vintas are the same kind of vessel. A vessel you leave stays anchored where it is.
  Four fleet vintas start anchored beside Simaddang, Baung-Baung, Lambang-Lambang and Sirommon.
- **Collisions:** boats are circles (radius 4.8 m x scale/1.85). Anchored boats never move; moving boats are pushed apart.
  Dash cannot walk through a hull or its outriggers.
- **Fast travel:** the boat is moored in open water (deep centre, clear hull ring, open lane out) and faces away from the island when sailing.

## How to validate
**Automated** (`flutter test`)
- The `PlayerController` test checks walking onto a jetty and stopping at deep water.
- The `VintaController` and `AmbientArchipelagoLife` tests check wave buoyancy, boarding and docking.
- Known issue: the jetty test (`walks onto the wooden jetty and clamps against deep water`) currently fails because its expected limit (`-25`) is out of date (it gets about `-23.3`). Update the expectation or the walk limit.

**Manual**
1. Hold `W`: Dash walks at a calm pace. Hold `Shift`: he runs, clearly faster. The camera does not shake.
2. Stand next to a moored vinta and press `E` within 7 m: Dash boards. Stand 10 m away: nothing happens.
3. Sail next to another vinta (within 12 m): the "Hop onto the nearby Vinta" prompt appears and `E` moves you across.
4. Sail into an island or another boat: the boat is pushed away and never gets stuck.
5. Leave a boat with `E`: it stays anchored where you left it.
6. Use Sail or fast travel from the map: the boat starts in open water, facing away from the island, with a clear way out.
7. Walk into a hull or its outriggers: Dash is blocked and his feet stay on the ground.
