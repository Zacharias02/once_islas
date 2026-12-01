# Banner planes - spec

## Goal
Three Google-coloured biplanes towing a banner that reads "Google DevFest ZamPen 2026".

## Behaviour
- Plane: red fuselage, yellow top wing, blue bottom wing, green tail, spinning propeller. Built in code, scaled 1.6x.
- Banner: white cloth, Google-colour edge stripes, two lines of text coloured like the Google logo (blue, red, yellow, blue, green, red). Waves in the wind. Two layers so it reads left to right from either side.
- Flights: plane 1 at 68-88 m, plane 2 at 50-66 m (reverse direction, smaller loop), plane 3 at 89-107 m (wider loop). Speeds 38, 34 and 42 m/s. Different height bands, so they never collide.

## How to validate
**Preview without the game**
- `dart run tool/preview_banner_plane.dart <output-dir>` writes PNG views of the plane and banner. Check the colours and that the text reads left to right from both sides.

**Manual**
1. Look up from any island: three planes are visible at different heights and never cross each other.
2. The banner reads "Google DevFest ZamPen 2026" in Google colours and is not mirrored from either side.
3. The banner ripples and the propeller spins; the plane banks into turns.
4. In the montage, the plane shots (4 and 5) show a plane and its banner clearly.
