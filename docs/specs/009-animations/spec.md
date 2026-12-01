# Animations - spec

## Goal
Everything that moves reads smoothly and responds to what the player does, at 60 fps.

## Dash (skeletal clips in `dash.glb`)
Clips: `Idle`, `Walk`, `Run`, `JumpStart`, `Jump`, `JumpLand`, `Blink` (always on at low weight).
- **Locomotion blend:** from speed. Above 0.1 m/s Idle fades into Walk; Run takes over from 3.2 m/s (2.2 m/s while run mode is on). Weights ease at rate 12 per second.
- **Walk and run playback speed** follows movement speed (walk 0.65-1.05x, run 0.88-1.35x).
- **Jump:** `JumpStart` blends into the looping `Jump` over 0.18 s; `JumpLand` plays for 0.34 s and fades faster if Dash keeps moving. Jump rate 20 per second.
- **Body:** turns toward the movement direction (rate 14), tilts up to 0.34 rad with the ground slope, bobs slightly while walking. The camera ignores the bob.
- **Aboard a boat:** Dash is scaled to 0.56 and placed on the bow deck; clips keep running.

## Boats
- Four-point wave buoyancy (heave, pitch, roll), smoothed at rate 8.5.
- Sail cloth and pennant flags are re-animated every frame; sails use a different pattern per vessel.
- Wakes (Kelvin trail) are drawn by the ocean shader for moving vessels only.

## World
- **Ocean:** 16 Gerstner waves, shore damping, foam and caustics in `ocean.fmat`.
- **Palms:** fronds sway in the wind; sea birds flap and bank on loops.
- **Beach life:** crabs scuttle sideways, starfish rest on the sand. Footprints fade after 16 s; wading makes ripples and splashes.
- **Time of day:** sun, sky, ocean and terrain blend smoothly (2.4 s, or 12 s in the montage sunset).

## Banner planes
- Propeller spins; the plane banks into turns and pitches with the climb.
- The banner cloth ripples with two travelling waves and a small sag; amplitude grows toward the tail.

## Cameras and screens
- **Third-person camera:** follows a smoothed ground height (rate 5), no walk-bob.
- **Drone:** auto tour on a spline, or free flight with a spinning gimbal.
- **Montage:** orbits, cranes, straight-down rise with a turning "up" vector, tracked actors; 0.45 s black dip between shots.
- **Loading screen:** a small vinta bobs and tilts, the camera swings slowly around it, dots cycle after "Loading Once Islas".
- **Fades:** 0.9 s loading fade-out; 0.7 s black fade when leaving the montage.

## How to validate
**Manual**
1. Dash: stand still (Idle with an occasional blink), walk (Walk), hold `Shift` (Run), press `Space` (JumpStart, Jump, JumpLand). Each change blends with no pop.
2. Walk and run speed of the animation follows how fast Dash moves, and the camera stays steady.
3. Board a boat: Dash shrinks to the bow deck and keeps animating; the boat pitches and rolls on the waves and its sail moves.
4. Fast-moving vintas leave a V-shaped wake; anchored ones do not.
5. Palms sway, birds flap, crabs scuttle sideways, and footprints fade after about 16 s.
6. Planes bank into turns and the banner ripples.
7. Check smoothness at 60 fps. In debug mode use the Flutter performance overlay (`P` in the `flutter run` terminal).
