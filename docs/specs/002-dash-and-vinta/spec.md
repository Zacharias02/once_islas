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
