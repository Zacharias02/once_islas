import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

/// Metadata and geomorphology parameters for each of the 11 islands of
/// **Once Islas** (Barangays Panubigan & Dita, Zamboanga City, Philippines).
class OnceIslaInfo {
  const OnceIslaInfo({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.centerX,
    required this.centerZ,
    required this.radiusX,
    required this.radiusZ,
    required this.rotation,
    required this.peakHeight,
    required this.rockiness,
    required this.terraceStrength,
    required this.landingX,
    required this.landingZ,
  });

  final int id;
  final String name;
  final String subtitle;
  final double centerX;
  final double centerZ;
  final double radiusX;
  final double radiusZ;
  final double rotation;
  final double peakHeight;

  /// `0.0` = pure powdery coral sandbar island, `1.0` = dramatic wave-cut rock
  /// terraces and dark karst/volcanic sea cliffs.
  final double rockiness;

  /// Strength of stepped wave-cut rock ledges near sea level (`0.0 .. 1.0`).
  final double terraceStrength;

  /// Recommended shallow anchorage / beach landing point for fast-travel or docking.
  final double landingX;
  final double landingZ;

  vm.Vector2 get center => vm.Vector2(centerX, centerZ);
  vm.Vector2 get landingPoint => vm.Vector2(landingX, landingZ);
  double get maxRadius => math.max(radiusX, radiusZ);
}

/// Capsule / spit primitive for crescent white-sandbars, inter-island tombolos,
/// and wave-washed rock shelves.
class _SandbarOrShelf {
  const _SandbarOrShelf({
    required this.ax,
    required this.az,
    required this.bx,
    required this.bz,
    required this.width,
    required this.peakHeight,
    required this.isRockyShelf,
  });

  final double ax;
  final double az;
  final double bx;
  final double bz;
  final double width;
  final double peakHeight;
  final bool isRockyShelf;
}

/// Full result of sampling the Once Islas open-world terrain at `(x, z)`.
class TerrainSample {
  const TerrainSample({
    required this.height,
    required this.rockiness,
    required this.sandbarFactor,
  });

  final double height;
  final double rockiness;
  final double sandbarFactor;
}

/// Procedural **Once Islas (11 Islands of Zamboanga)** open-world archipelago
/// heightfield, crescent sandbar spits, wave-cut coastal rock terraces,
/// 3D rock formation / sea-stack mesh generator, and walkable shoreline queries.
class IslandTerrain {
  const IslandTerrain._();

  /// Center of Island 1 — Sallangan (Main Starting Island near Panubigan Port).
  static final vm.Vector2 islandACenter = vm.Vector2(0.0, 0.0);
  static const double islandARadius = 32.0;

  /// Center of Island 7 — Baguias (Central Hub Islet across the first channel).
  static final vm.Vector2 islandBCenter = vm.Vector2(0.0, -140.0);
  static const double islandBRadius = 22.0;

  /// Wooden jetty placement on Sallangan's north shore (`z` from `-18.5` to `-33.5`).
  static const double jettyCenterX = 0.0;
  static const double jettyStartZ = -18.5;
  static const double jettyEndZ = -33.5;
  static const double jettyHalfWidth = 1.08;
  static const double jettyDeckElevation = 1.015;

  /// Every wooden pier in the archipelago `(x, z)` of its landward end and `yaw`.
  /// Each deck is `2.1 m` wide and runs `15 m` out along its local `-Z` axis.
  static const List<({double x, double z, double yaw})> jetties =
      <({double x, double z, double yaw})>[
        (x: 0.0, z: -18.5, yaw: 0.0), // Sallangan
        (x: 72.0, z: -412.0, yaw: 1.15), // Sirommon
      ];

  /// Terrain mesh grid bounds & resolution (shared between `buildTerrainMeshData`
  /// and exact barycentric triangle height/normal queries so Dash's feet always
  /// sit flush on the actual rendered GPU triangles, even on slopes).
  static const double meshMinX = -460.0;
  static const double meshMaxX = 560.0;
  static const double meshMinZ = -575.0;
  static const double meshMaxZ = 115.0;
  static const int meshCols = 230;
  static const int meshRows = 210;

  /// Dash's horizontal collision radius on foot (meters).
  static const double dashCollisionRadius = 0.34;

  /// Full-sized Nipa Cottages across all 11 islands of Once Islas (used for both
  /// 3D scene placement and solid house OBB collision resolution).
  static const List<({double x, double z, double yaw, double scale})>
  hutPlacements = <({double x, double z, double yaw, double scale})>[
    // 1. Sallangan main beach cottages
    (x: -14.5, z: 6.0, yaw: 0.55, scale: 1.42),
    (x: 24.0, z: 18.0, yaw: -0.45, scale: 1.35),
    // 2. Simaddang rock terrace shelter
    (x: 132.0, z: 24.0, yaw: -0.60, scale: 1.35),
    // 3. Buh-Buh twin-sandbar eco cottages
    (x: 228.0, z: -78.0, yaw: 0.85, scale: 1.40),
    // 4. Baung-Baung ridge hut
    (x: 348.0, z: -112.0, yaw: -1.10, scale: 1.36),
    // 5. Bisaya-Bisaya cliffside viewpoint pavilion
    (x: 446.0, z: -32.0, yaw: 0.70, scale: 1.50),
    // 6. Lambang-Lambang sandbar cottage
    (x: -162.0, z: -130.0, yaw: -0.35, scale: 1.35),
    // 7. Baguias central lagoon shelter
    (x: 6.0, z: -156.0, yaw: -0.40, scale: 1.38),
    // 8. Kabugan grand island eco-lodge
    (x: -166.0, z: -322.0, yaw: 0.50, scale: 1.55),
    (x: -192.0, z: -344.0, yaw: 1.10, scale: 1.38),
    // 9. Panganak coral sandbar hut
    (x: 174.0, z: -312.0, yaw: -0.75, scale: 1.32),
    // 10. Sirommon crescent sandbar twin cottages
    (x: 42.0, z: -428.0, yaw: 0.45, scale: 1.45),
    (x: 22.0, z: -438.0, yaw: 0.95, scale: 1.36),
    // 11. Lampinigin outer gulf shelter
    (x: -318.0, z: -470.0, yaw: 1.25, scale: 1.35),
  ];

  /// Tall tropical coconut palm trees across all 11 islands (used for both
  /// 3D scene placement and solid tree-trunk collision resolution).
  static const List<({double x, double z, double yaw, double scale})>
  palmPlacements = <({double x, double z, double yaw, double scale})>[
    // 1. Sallangan palms
    (x: -16.5, z: -4.0, yaw: 0.4, scale: 1.52),
    (x: -22.0, z: 12.5, yaw: 1.8, scale: 1.40),
    (x: 15.5, z: -5.5, yaw: 2.7, scale: 1.58),
    (x: 22.0, z: 8.5, yaw: 4.1, scale: 1.45),
    (x: 8.5, z: 22.5, yaw: 5.2, scale: 1.50),
    (x: -12.5, z: 26.0, yaw: 0.9, scale: 1.38),
    (x: -38.0, z: 24.0, yaw: 2.1, scale: 1.44),
    (x: 36.0, z: 26.0, yaw: 3.4, scale: 1.48),
    (x: 0.0, z: 32.0, yaw: 1.2, scale: 1.60),
    (x: -56.0, z: 28.0, yaw: 4.6, scale: 1.35),
    // 2. Simaddang palms
    (x: 126.0, z: 30.0, yaw: 1.1, scale: 1.50),
    (x: 148.0, z: 20.0, yaw: 3.2, scale: 1.42),
    (x: 138.0, z: 38.0, yaw: 4.7, scale: 1.62),
    (x: 118.0, z: 16.0, yaw: 0.5, scale: 1.38),
    (x: 154.0, z: 32.0, yaw: 2.3, scale: 1.46),
    // 3. Buh-Buh palms
    (x: 222.0, z: -68.0, yaw: 0.8, scale: 1.56),
    (x: 246.0, z: -78.0, yaw: 2.4, scale: 1.48),
    (x: 234.0, z: -58.0, yaw: 3.9, scale: 1.42),
    (x: 206.0, z: -112.0, yaw: 5.1, scale: 1.36),
    (x: 194.0, z: -132.0, yaw: 1.4, scale: 1.40),
    (x: 252.0, z: -64.0, yaw: 0.2, scale: 1.52),
    // 4. Baung-Baung palms
    (x: 342.0, z: -122.0, yaw: 1.9, scale: 1.58),
    (x: 366.0, z: -108.0, yaw: 3.6, scale: 1.46),
    (x: 352.0, z: -98.0, yaw: 0.3, scale: 1.42),
    (x: 372.0, z: -124.0, yaw: 4.8, scale: 1.54),
    // 5. Bisaya-Bisaya palms
    (x: 438.0, z: -22.0, yaw: 0.7, scale: 1.65),
    (x: 462.0, z: -36.0, yaw: 2.3, scale: 1.55),
    (x: 474.0, z: -18.0, yaw: 3.8, scale: 1.48),
    (x: 452.0, z: -8.0, yaw: 5.4, scale: 1.44),
    (x: 426.0, z: -46.0, yaw: 1.6, scale: 1.38),
    (x: 398.0, z: -72.0, yaw: 4.1, scale: 1.32),
    // 6. Lambang-Lambang twin-island palms
    (x: -176.0, z: -118.0, yaw: 1.2, scale: 1.54),
    (x: -154.0, z: -112.0, yaw: 2.9, scale: 1.45),
    (x: -168.0, z: -138.0, yaw: 4.4, scale: 1.42),
    (x: -156.0, z: -186.0, yaw: 0.6, scale: 1.38),
    (x: -148.0, z: -204.0, yaw: 3.1, scale: 1.34),
    // 7. Baguias palms
    (x: -14.0, z: -142.0, yaw: 1.2, scale: 1.52),
    (x: 12.0, z: -144.0, yaw: 3.5, scale: 1.44),
    (x: -4.0, z: -162.0, yaw: 4.8, scale: 1.60),
    (x: 24.0, z: -164.0, yaw: 2.0, scale: 1.48),
    (x: -22.0, z: -160.0, yaw: 0.7, scale: 1.42),
    (x: 38.0, z: -138.0, yaw: 3.9, scale: 1.36),
    // 8. Kabugan grand forest palms
    (x: -202.0, z: -344.0, yaw: 0.5, scale: 1.72),
    (x: -178.0, z: -358.0, yaw: 1.9, scale: 1.62),
    (x: -154.0, z: -332.0, yaw: 3.4, scale: 1.56),
    (x: -188.0, z: -314.0, yaw: 4.9, scale: 1.50),
    (x: -138.0, z: -308.0, yaw: 2.6, scale: 1.44),
    (x: -218.0, z: -326.0, yaw: 0.8, scale: 1.48),
    (x: -166.0, z: -372.0, yaw: 4.2, scale: 1.46),
    // 9. Panganak palms
    (x: 162.0, z: -322.0, yaw: 1.5, scale: 1.52),
    (x: 182.0, z: -308.0, yaw: 3.7, scale: 1.44),
    (x: 168.0, z: -298.0, yaw: 5.0, scale: 1.40),
    (x: 202.0, z: -298.0, yaw: 0.4, scale: 1.34),
    // 10. Sirommon crescent sandbar & lagoon palms
    (x: 14.0, z: -428.0, yaw: 0.9, scale: 1.62),
    (x: 34.0, z: -448.0, yaw: 2.5, scale: 1.54),
    (x: 48.0, z: -435.0, yaw: 4.0, scale: 1.48),
    (x: 24.0, z: -418.0, yaw: 5.3, scale: 1.44),
    (x: 68.0, z: -422.0, yaw: 1.7, scale: 1.38),
    (x: 94.0, z: -408.0, yaw: 3.2, scale: 1.32),
    // 11. Lampinigin palms
    (x: -328.0, z: -482.0, yaw: 1.1, scale: 1.56),
    (x: -304.0, z: -472.0, yaw: 2.8, scale: 1.48),
    (x: -315.0, z: -458.0, yaw: 4.5, scale: 1.42),
    (x: -358.0, z: -456.0, yaw: 0.3, scale: 1.34),
  ];

  /// 3D rock & boulder 2D colliders `(x, z, radius)` populated by `buildRockFormationsMeshData`.
  static final List<({double x, double z, double radius})> _rockColliders =
      <({double x, double z, double radius})>[];

  /// All 11 real named islands of Once Islas in Zamboanga City, sized up to grand
  /// open-world proportions relative to Dash and the vinta fleet.
  static const List<OnceIslaInfo> islas = <OnceIslaInfo>[
    // 1. Sallangan (Southwest starting island near Panubigan Port)
    OnceIslaInfo(
      id: 1,
      name: 'Sallangan',
      subtitle: 'Panubigan Port Gateway & Twin Sandbar Cove',
      centerX: 0.0,
      centerZ: 0.0,
      radiusX: 40.0,
      radiusZ: 32.0,
      rotation: 0.0,
      peakHeight: 5.20,
      rockiness: 0.28,
      terraceStrength: 0.25,
      landingX: 0.0,
      landingZ: -26.0,
    ),
    // 2. Simaddang (South-central rocky headland island)
    OnceIslaInfo(
      id: 2,
      name: 'Simaddang',
      subtitle: 'Wave-Cut Ochre Rock Terraces & Coral Shallows',
      centerX: 138.0,
      centerZ: 26.0,
      radiusX: 46.0,
      radiusZ: 38.0,
      rotation: 0.45,
      peakHeight: 8.80,
      rockiness: 0.80,
      terraceStrength: 0.82,
      landingX: 98.0,
      landingZ: 8.0,
    ),
    // 3. Buh-Buh (Central-south twin-lobed sandbar & cottage island)
    OnceIslaInfo(
      id: 3,
      name: 'Buh-Buh',
      subtitle: 'Twin-Lobe Tidal Sandbar & Emerald Reef Flats',
      centerX: 235.0,
      centerZ: -75.0,
      radiusX: 54.0,
      radiusZ: 44.0,
      rotation: -0.35,
      peakHeight: 9.20,
      rockiness: 0.42,
      terraceStrength: 0.40,
      landingX: 196.0,
      landingZ: -102.0,
    ),
    // 4. Baung-Baung (Southeast forested ridge & rocky cove)
    OnceIslaInfo(
      id: 4,
      name: 'Baung-Baung',
      subtitle: 'Karst Coastal Ledges & Kayaking Channel',
      centerX: 355.0,
      centerZ: -115.0,
      radiusX: 50.0,
      radiusZ: 42.0,
      rotation: 0.60,
      peakHeight: 11.20,
      rockiness: 0.76,
      terraceStrength: 0.75,
      landingX: 314.0,
      landingZ: -96.0,
    ),
    // 5. Bisaya-Bisaya (Famous southeastern cliff, rock lagoon & sea-stack island)
    OnceIslaInfo(
      id: 5,
      name: 'Bisaya-Bisaya',
      subtitle: 'Dramatic Sea Cliffs, Wave-Cut Rock Lagoon & Stacks',
      centerX: 455.0,
      centerZ: -28.0,
      radiusX: 66.0,
      radiusZ: 56.0,
      rotation: -0.50,
      peakHeight: 16.50,
      rockiness: 0.95,
      terraceStrength: 0.95,
      landingX: 398.0,
      landingZ: -64.0,
    ),
    // 6. Lambang-Lambang (West-central twin sandbar-connected island)
    OnceIslaInfo(
      id: 6,
      name: 'Lambang-Lambang',
      subtitle: 'Twin Islets Linked by a Walkable White Sandbar',
      centerX: -165.0,
      centerZ: -125.0,
      radiusX: 48.0,
      radiusZ: 42.0,
      rotation: 0.25,
      peakHeight: 7.60,
      rockiness: 0.34,
      terraceStrength: 0.30,
      landingX: -138.0,
      landingZ: -158.0,
    ),
    // 7. Baguias (Central heart of Once Islas with curving white sandbar spit)
    OnceIslaInfo(
      id: 7,
      name: 'Baguias',
      subtitle: 'Central Archipelago Spit & Turquoise Sandbar',
      centerX: 0.0,
      centerZ: -140.0,
      radiusX: 42.0,
      radiusZ: 22.0,
      rotation: 0.0,
      peakHeight: 4.85,
      rockiness: 0.22,
      terraceStrength: 0.20,
      landingX: 24.0,
      landingZ: -134.0,
    ),
    // 8. Kabugan (Largest forested island in the northwest-center)
    OnceIslaInfo(
      id: 8,
      name: 'Kabugan',
      subtitle: 'Grand Forested Ridge, Sea Cliffs & Mangrove Bay',
      centerX: -178.0,
      centerZ: -335.0,
      radiusX: 84.0,
      radiusZ: 68.0,
      rotation: 0.40,
      peakHeight: 14.80,
      rockiness: 0.64,
      terraceStrength: 0.68,
      landingX: -112.0,
      landingZ: -294.0,
    ),
    // 9. Panganak (Northeast coral-ringed sandbar jewel islet)
    OnceIslaInfo(
      id: 9,
      name: 'Panganak',
      subtitle: 'Powdery Coral Sandbar & Shallow Snorkeling Reef',
      centerX: 172.0,
      centerZ: -315.0,
      radiusX: 42.0,
      radiusZ: 36.0,
      rotation: -0.30,
      peakHeight: 5.80,
      rockiness: 0.18,
      terraceStrength: 0.15,
      landingX: 204.0,
      landingZ: -296.0,
    ),
    // 10. Sirommon (Northern crown-jewel island with sweeping crescent sandbar)
    OnceIslaInfo(
      id: 10,
      name: 'Sirommon',
      subtitle: 'Iconic Sweeping Crescent White Sandbar & Lagoon',
      centerX: 32.0,
      centerZ: -435.0,
      radiusX: 58.0,
      radiusZ: 48.0,
      rotation: 0.20,
      peakHeight: 9.40,
      rockiness: 0.25,
      terraceStrength: 0.25,
      landingX: 88.0,
      landingZ: -412.0,
    ),
    // 11. Lampinigin (Northwesternmost twin sandbar island facing Moro Gulf)
    OnceIslaInfo(
      id: 11,
      name: 'Lampinigin',
      subtitle: 'Outer Moro Gulf Twin Islet & Long Sand Spit',
      centerX: -315.0,
      centerZ: -475.0,
      radiusX: 50.0,
      radiusZ: 42.0,
      rotation: -0.45,
      peakHeight: 8.20,
      rockiness: 0.48,
      terraceStrength: 0.50,
      landingX: -355.0,
      landingZ: -456.0,
    ),
  ];

  /// Secondary island ridges, twin lobes, satellite sea-stack islets, crescent
  /// white-sandbar spits, and inter-island shallow reef bridges.
  static const List<_SandbarOrShelf> _spitsAndShelves = <_SandbarOrShelf>[
    // Sallangan expansive southern & eastern hill ridge (makes Sallangan ~150m wide!)
    _SandbarOrShelf(
      ax: -46.0,
      az: 24.0,
      bx: 48.0,
      bz: 28.0,
      width: 40.0,
      peakHeight: 6.80,
      isRockyShelf: false,
    ),
    // Sallangan southwest twin sandbar peninsula
    _SandbarOrShelf(
      ax: -32.0,
      az: 18.0,
      bx: -88.0,
      bz: 38.0,
      width: 30.0,
      peakHeight: 1.45,
      isRockyShelf: false,
    ),
    // Lambang-Lambang walkable twin-island sandbar tombolo + north lobe
    _SandbarOrShelf(
      ax: -165.0,
      az: -152.0,
      bx: -148.0,
      bz: -218.0,
      width: 34.0,
      peakHeight: 1.65,
      isRockyShelf: false,
    ),
    // Baguias northern main ridge expansion (makes Baguias ~115m wide!)
    _SandbarOrShelf(
      ax: -24.0,
      az: -162.0,
      bx: 36.0,
      bz: -166.0,
      width: 34.0,
      peakHeight: 6.20,
      isRockyShelf: false,
    ),
    // Baguias sweeping eastern white sandbar tail
    _SandbarOrShelf(
      ax: 22.0,
      az: -142.0,
      bx: 86.0,
      bz: -124.0,
      width: 30.0,
      peakHeight: 1.15,
      isRockyShelf: false,
    ),
    // Buh-Buh northern twin lobe & tidal sandbar bridge
    _SandbarOrShelf(
      ax: 218.0,
      az: -96.0,
      bx: 186.0,
      bz: -148.0,
      width: 36.0,
      peakHeight: 1.45,
      isRockyShelf: false,
    ),
    // Bisaya-Bisaya wave-cut rocky sea-stack ledge & tidal pool shelf (Images 3 & 6)
    _SandbarOrShelf(
      ax: 422.0,
      az: -54.0,
      bx: 376.0,
      bz: -96.0,
      width: 38.0,
      peakHeight: 2.15,
      isRockyShelf: true,
    ),
    // Simaddang rocky reef spit toward Buh-Buh
    _SandbarOrShelf(
      ax: 162.0,
      az: 8.0,
      bx: 198.0,
      bz: -26.0,
      width: 32.0,
      peakHeight: 0.95,
      isRockyShelf: true,
    ),
    // Panganak crescent coral sandbar spit
    _SandbarOrShelf(
      ax: 192.0,
      az: -306.0,
      bx: 246.0,
      bz: -278.0,
      width: 34.0,
      peakHeight: 1.10,
      isRockyShelf: false,
    ),
    // Sirommon iconic sweeping hook-shaped crescent white sandbar (Image 4 & 5)
    _SandbarOrShelf(
      ax: 62.0,
      az: -426.0,
      bx: 138.0,
      bz: -392.0,
      width: 38.0,
      peakHeight: 1.35,
      isRockyShelf: false,
    ),
    _SandbarOrShelf(
      ax: 138.0,
      az: -392.0,
      bx: 166.0,
      bz: -422.0,
      width: 28.0,
      peakHeight: 0.75,
      isRockyShelf: false,
    ),
    // Kabugan southeast sandy peninsula spit
    _SandbarOrShelf(
      ax: -124.0,
      az: -306.0,
      bx: -78.0,
      bz: -276.0,
      width: 38.0,
      peakHeight: 1.25,
      isRockyShelf: false,
    ),
    // Lampinigin outer sandbar spit & western twin islet
    _SandbarOrShelf(
      ax: -342.0,
      az: -466.0,
      bx: -405.0,
      bz: -444.0,
      width: 34.0,
      peakHeight: 1.35,
      isRockyShelf: false,
    ),
  ];

  /// Fast deterministic 2D value noise for organic rock & hill detail.
  static double _hash2(int x, int z) {
    var n = (x * 374761393 + z * 668265263) & 0x7fffffff;
    n = ((n >> 13) ^ n) * 1274126177;
    n = ((n >> 16) ^ n) & 0x7fffffff;
    return n / 0x7fffffff;
  }

  static double _noise2(double x, double z) {
    final ix = x.floor();
    final iz = z.floor();
    final fx = x - ix;
    final fz = z - iz;
    final ux = fx * fx * (3.0 - 2.0 * fx);
    final uz = fz * fz * (3.0 - 2.0 * fz);
    final a = _hash2(ix, iz);
    final b = _hash2(ix + 1, iz);
    final c = _hash2(ix, iz + 1);
    final d = _hash2(ix + 1, iz + 1);
    return (a * (1.0 - ux) + b * ux) * (1.0 - uz) +
        (c * (1.0 - ux) + d * ux) * uz;
  }

  static double _fbm2(double x, double z) {
    var v = 0.0;
    v += 0.55 * _noise2(x, z);
    v += 0.30 * _noise2(x * 2.13 + 17.3, z * 2.13 - 11.7);
    v += 0.15 * _noise2(x * 4.41 - 23.1, z * 4.41 + 31.9);
    return v;
  }

  /// Evaluates the full Once Islas archipelago terrain height, local rockiness,
  /// and sandbar factor at world coordinates `(x, z)`.
  static TerrainSample sampleTerrain(double x, double z) {
    var bestHeight = -4.5;
    var dominantRockiness = 0.0;
    var dominantSandbar = 0.0;

    // 1. Evaluate all 11 primary islands
    for (var i = 0; i < islas.length; i++) {
      final isla = islas[i];
      final dx = x - isla.centerX;
      final dz = z - isla.centerZ;
      // Quick bounding box reject before trig
      final maxR = isla.maxRadius * 1.55;
      if (dx.abs() > maxR || dz.abs() > maxR) continue;

      final cosR = math.cos(isla.rotation);
      final sinR = math.sin(isla.rotation);
      final lx = dx * cosR + dz * sinR;
      final lz = -dx * sinR + dz * cosR;

      final ellipR = math.sqrt(
        (lx * lx) / (isla.radiusX * isla.radiusX) +
            (lz * lz) / (isla.radiusZ * isla.radiusZ),
      );
      final ang = math.atan2(lz, lx);

      // Preserve exact contour formula on Island 1 (Sallangan) & Island 7 (Baguias)
      double contourMod;
      if (isla.id == 1) {
        contourMod =
            1.0 + 0.10 * math.sin(ang * 3.0) + 0.07 * math.cos(ang * 2.0);
      } else if (isla.id == 7) {
        contourMod =
            1.0 + 0.09 * math.cos(ang * 3.0) - 0.06 * math.sin(ang * 2.0);
      } else {
        contourMod = 1.0 +
            0.12 * math.sin(ang * 3.0 + isla.id) +
            0.08 * math.cos(ang * 2.0 - isla.id * 0.7) +
            0.05 * math.sin(ang * 5.0);
      }

      final norm = ellipR / contourMod;
      final outerReach = (isla.id == 1) ? 1.35 : 1.40;
      if (norm < outerReach) {
        final t = (1.0 - norm / outerReach).clamp(0.0, 1.0);
        final smoothT = t * t * (3.0 - 2.0 * t);
        var h = -4.5 + (4.5 + isla.peakHeight) * smoothT;

        // Organic surface micro-undulations (rolling beach berms, sand dunes & hillocks)
        // on all islands while preserving exact jetty deck entrance height
        if (h > -0.45 && !(isla.id == 1 && x.abs() < 2.5 && z < -16.0)) {
          final dune1 = _noise2(x * 0.11 + isla.id * 5.3, z * 0.11 - isla.id * 3.7);
          final dune2 = _noise2(x * 0.26 - 11.4, z * 0.26 + 19.2);
          final landFade = ((h + 0.45) / 1.4).clamp(0.0, 1.0);
          h += ((dune1 - 0.48) * 0.42 + (dune2 - 0.5) * 0.18) * landFade;
        }

        // Add wave-cut coastal rock terraces and karst ridge detail on rocky islands
        if (isla.terraceStrength > 0.30 && h > -0.8) {
          final n = _fbm2(x * 0.055, z * 0.055);
          // Stepped wave-cut rock ledges between -0.2m and +2.6m (Images 3 & 6)
          if (h > -0.35 && h < 2.65) {
            final stepPhase = h * 2.2;
            final terraceStep =
                (stepPhase - math.sin(stepPhase * math.pi * 2.0) * 0.18) / 2.2;
            h = h * (1.0 - isla.terraceStrength * 0.55) +
                terraceStep * (isla.terraceStrength * 0.55);
          }
          // Upper rocky ridge relief
          if (h > 1.2) {
            h += (n - 0.45) * isla.peakHeight * 0.28 * isla.rockiness;
          }
        }

        if (h > bestHeight) {
          bestHeight = h;
          dominantRockiness = isla.rockiness;
          // Sandy beach apron on low-rockiness shores
          if (h >= -0.6 && h <= 1.25 && isla.rockiness < 0.45) {
            dominantSandbar = math.max(dominantSandbar, 1.0 - isla.rockiness);
          }
        }
      }
    }

    // 2. Evaluate crescent white-sandbar spits, inter-island tombolos & rock shelves
    for (var i = 0; i < _spitsAndShelves.length; i++) {
      final s = _spitsAndShelves[i];
      final abx = s.bx - s.ax;
      final abz = s.bz - s.az;
      final abLen2 = abx * abx + abz * abz;
      final u =
          (((x - s.ax) * abx + (z - s.az) * abz) / abLen2).clamp(0.0, 1.0);
      final px = s.ax + u * abx;
      final pz = s.az + u * abz;
      final dx = x - px;
      final dz = z - pz;
      final dist = math.sqrt(dx * dx + dz * dz);

      // Taper width slightly toward the tip of the spit
      final localWidth = s.width * (1.05 - 0.30 * u);
      final norm = dist / localWidth;
      if (norm < 1.45) {
        final t = (1.0 - norm / 1.45).clamp(0.0, 1.0);
        final smooth = t * t * (3.0 - 2.0 * t);
        // Gentle elevation profile along the spit (slightly lower at tip)
        final tipFade = 1.0 - 0.35 * (u * u);
        var h = -4.5 + (4.5 + s.peakHeight * tipFade) * smooth;

        if (s.isRockyShelf && h > -0.6) {
          final rockNoise = _fbm2(x * 0.09, z * 0.09);
          h += (rockNoise - 0.42) * 0.85;
        }

        if (h > bestHeight) {
          bestHeight = h;
          if (s.isRockyShelf) {
            dominantRockiness = 0.92;
            dominantSandbar = 0.0;
          } else {
            dominantRockiness = 0.05;
            dominantSandbar = smooth;
          }
        } else if (!s.isRockyShelf && smooth > 0.35 && bestHeight < 1.4) {
          dominantSandbar = math.max(dominantSandbar, smooth * 0.85);
        }
      }
    }

    return TerrainSample(
      height: bestHeight,
      rockiness: dominantRockiness.clamp(0.0, 1.0),
      sandbarFactor: dominantSandbar.clamp(0.0, 1.0),
    );
  }

  /// Analytic terrain height $h(x, z)$ shared with walking, vinta collision, and tests.
  static double sampleSandHeight(double x, double z) =>
      sampleTerrain(x, z).height;

  /// Returns the closest `OnceIslaInfo` to `(x, z)`.
  static OnceIslaInfo findNearestIsla(double x, double z) {
    var best = islas.first;
    var bestDist2 = double.infinity;
    for (final isla in islas) {
      final dx = x - isla.centerX;
      final dz = z - isla.centerZ;
      final d2 = dx * dx + dz * dz;
      if (d2 < bestDist2) {
        bestDist2 = d2;
        best = isla;
      }
    }
    return best;
  }

  /// Returns the island whose shoreline or interior contains `(x, z)` within
  /// `extraMargin` meters of its radius, or `null` if in open channel water.
  static OnceIslaInfo? findActiveIsla(
    double x,
    double z, {
    double extraMargin = 22.0,
  }) {
    OnceIslaInfo? match;
    var bestScore = double.infinity;
    for (final isla in islas) {
      final dx = x - isla.centerX;
      final dz = z - isla.centerZ;
      final dist = math.sqrt(dx * dx + dz * dz);
      final threshold = isla.maxRadius + extraMargin;
      if (dist <= threshold && dist < bestScore) {
        bestScore = dist;
        match = isla;
      }
    }
    return match;
  }

  /// Finds the nearest spot to [isla]'s landing point where a whole vinta hull
  /// (bow, stern and both outriggers) floats in open water with room to sail off,
  /// keeping at least [minGap] metres from every point in [avoid].
  static ({double x, double z}) findOpenWaterMooring(
    OnceIslaInfo isla, {
    List<vm.Vector2> avoid = const <vm.Vector2>[],
    double minGap = 12.0,
  }) {
    bool hullClear(double x, double z) {
      for (final a in avoid) {
        final dx = a.x - x;
        final dz = a.y - z;
        if (dx * dx + dz * dz < minGap * minGap) return false;
      }
      if (sampleSandHeight(x, z) > -1.0) return false;
      const r = 4.5;
      for (var i = 0; i < 8; i++) {
        final a = i * math.pi / 4.0;
        if (sampleSandHeight(x + math.cos(a) * r, z + math.sin(a) * r) > -0.6) {
          return false;
        }
      }
      for (var i = 0; i < 8; i++) {
        final a = i * math.pi / 4.0;
        var open = true;
        for (var d = 6.0; d <= 24.0; d += 6.0) {
          if (sampleSandHeight(x + math.cos(a) * d, z + math.sin(a) * d) >
              -0.4) {
            open = false;
            break;
          }
        }
        if (open) return true;
      }
      return false;
    }

    final baseAngle = math.atan2(
      isla.landingZ - isla.centerZ,
      isla.landingX - isla.centerX,
    );
    for (var r = 6.0; r <= 90.0; r += 3.0) {
      for (var k = 0; k < 24; k++) {
        final sign = k.isEven ? 1.0 : -1.0;
        final a = baseAngle + sign * ((k + 1) ~/ 2) * (math.pi / 12.0);
        final x = isla.landingX + math.cos(a) * r;
        final z = isla.landingZ + math.sin(a) * r;
        if (hullClear(x, z)) return (x: x, z: z);
      }
    }
    return (x: isla.landingX, z: isla.landingZ);
  }

  /// Finds a safe walkable beach/sandbar/rock-ledge point near `(fromX, fromZ)`
  /// when Dash disembarks from the vinta onto any island or sandbar.
  static vm.Vector2 findNearestWalkableLanding(double fromX, double fromZ) {
    if (isWalkable(fromX, fromZ)) {
      return vm.Vector2(fromX, fromZ);
    }
    // Search outward in concentric rings up to 24m
    for (var r = 1.5; r <= 24.0; r += 1.5) {
      const steps = 20;
      for (var i = 0; i < steps; i++) {
        final ang = (i / steps) * math.pi * 2.0;
        final tx = fromX + math.cos(ang) * r;
        final tz = fromZ + math.sin(ang) * r;
        if (sampleSandHeight(tx, tz) >= 0.05) {
          return vm.Vector2(tx, tz);
        }
      }
    }
    // Fallback to nearest island's shoreline
    final nearest = findNearestIsla(fromX, fromZ);
    return vm.Vector2(nearest.centerX, nearest.centerZ);
  }

  /// Returns `true` if `(x, z)` is on the wooden jetty plank deck on Sallangan.
  static bool isOnJetty(double x, double z) {
    for (final j in jetties) {
      final dx = x - j.x;
      final dz = z - j.z;
      final cosY = math.cos(j.yaw);
      final sinY = math.sin(j.yaw);
      final lx = dx * cosY - dz * sinY;
      final lz = dx * sinY + dz * cosY;
      if (lx.abs() <= jettyHalfWidth && lz <= 0.3 && lz >= -15.2) return true;
    }
    return false;
  }

  /// Returns `true` if `(x, z)` is walkable by Dash on ANY of the 11 islands,
  /// tidal sandbars, wave-cut coastal rock terraces, or wooden jetty deck.
  static bool isWalkable(double x, double z) {
    if (isOnJetty(x, z)) return true;
    // Dash stays on the beach / wet sand and never wades out over the sea.
    return sampleSandHeight(x, z) >= -0.08;
  }

  /// Evaluates the exact rendered triangle surface height at `(x, z)` on the
  /// `meshCols x meshRows` GPU terrain mesh grid using barycentric interpolation
  /// matching the `v00-v01-v10` and `v10-v01-v11` triangle split in `buildTerrainMeshData`.
  static double sampleRenderedTriangleHeight(double x, double z) {
    if (x <= meshMinX || x >= meshMaxX || z <= meshMinZ || z >= meshMaxZ) {
      return sampleSandHeight(x, z);
    }
    const stepX = (meshMaxX - meshMinX) / (meshCols - 1);
    const stepZ = (meshMaxZ - meshMinZ) / (meshRows - 1);

    final gx = (x - meshMinX) / stepX;
    final gz = (z - meshMinZ) / stepZ;
    final c = gx.floor().clamp(0, meshCols - 2);
    final r = gz.floor().clamp(0, meshRows - 2);
    final fx = gx - c;
    final fz = gz - r;

    final x0 = meshMinX + c * stepX;
    final x1 = x0 + stepX;
    final z0 = meshMinZ + r * stepZ;
    final z1 = z0 + stepZ;

    final y00 = sampleSandHeight(x0, z0);
    final y10 = sampleSandHeight(x1, z0);
    final y01 = sampleSandHeight(x0, z1);
    final y11 = sampleSandHeight(x1, z1);

    if (fx + fz <= 1.0) {
      // Triangle 1: v00 (0,0), v01 (0,1), v10 (1,0)
      return y00 + fx * (y10 - y00) + fz * (y01 - y00);
    } else {
      // Triangle 2: v10 (1,0), v01 (0,1), v11 (1,1)
      return y11 + (1.0 - fx) * (y01 - y11) + (1.0 - fz) * (y10 - y11);
    }
  }

  /// Evaluates the smooth unit surface normal of the rendered terrain at `(x, z)`
  /// so Dash and his sand footprints tilt naturally with island slopes and dunes.
  static vm.Vector3 sampleRenderedTriangleNormal(double x, double z) {
    if (isOnJetty(x, z)) {
      return vm.Vector3(0.0, 1.0, 0.0);
    }
    const eps = 0.35;
    final hL = sampleRenderedTriangleHeight(x - eps, z);
    final hR = sampleRenderedTriangleHeight(x + eps, z);
    final hD = sampleRenderedTriangleHeight(x, z - eps);
    final hU = sampleRenderedTriangleHeight(x, z + eps);
    final dhdx = (hR - hL) / (2.0 * eps);
    final dhdz = (hU - hD) / (2.0 * eps);
    return vm.Vector3(-dhdx, 1.0, -dhdz).normalized();
  }

  /// Returns the walkable surface elevation under Dash's feet at `(x, z)`.
  /// Samples both the exact rendered GPU triangle height at Dash's center and
  /// his foot/body contact perimeter (`±0.20 m`) so his feet and round body never
  /// sink into concave triangle chords or uphill slopes.
  static double sampleWalkableSurfaceHeight(double x, double z) {
    final hCenter = sampleRenderedTriangleHeight(x, z);
    if (isOnJetty(x, z)) {
      return math.max(hCenter, jettyDeckElevation);
    }
    const footR = 0.20;
    final hN = sampleRenderedTriangleHeight(x, z - footR);
    final hS = sampleRenderedTriangleHeight(x, z + footR);
    final hE = sampleRenderedTriangleHeight(x + footR, z);
    final hW = sampleRenderedTriangleHeight(x - footR, z);
    final hPerimeterMax = math.max(math.max(hN, hS), math.max(hE, hW));

    // Light uphill support so feet don't sink into slopes, with only ~5 mm sole
    // clearance so Dash looks planted on the ground instead of hovering.
    final supportedY =
        math.max(hCenter, hCenter * 0.75 + hPerimeterMax * 0.25) + 0.005;
    return math.max(supportedY, -0.22);
  }

  /// Resolves 2D sliding collisions against all Nipa Houses (oriented boxes),
  /// Coconut Palm Tree trunks (cylinders), and 3D Rock Formations / Boulders.
  static vm.Vector2 resolveObstacleCollisions(
    vm.Vector2 desiredXZ, {
    double actorRadius = dashCollisionRadius,
  }) {
    var px = desiredXZ.x;
    var pz = desiredXZ.y;

    // 1. Nipa Houses (Oriented Bounding Boxes matching hut base & front steps)
    for (var i = 0; i < hutPlacements.length; i++) {
      final hut = hutPlacements[i];
      final dx = px - hut.x;
      final dz = pz - hut.z;
      if (dx * dx + dz * dz > 36.0) continue;

      final cosY = math.cos(hut.yaw);
      final sinY = math.sin(hut.yaw);
      // Transform world offset into hut local space
      final lx = dx * cosY - dz * sinY;
      final lz = dx * sinY + dz * cosY;

      final halfX = 1.92 * hut.scale + actorRadius;
      // Front steps extend to +2.35 in local +Z; back extends to -1.92
      final minZ = -1.92 * hut.scale - actorRadius;
      final maxZ = 2.32 * hut.scale + actorRadius;

      if (lx.abs() < halfX && lz > minZ && lz < maxZ) {
        final penLeft = (lx - (-halfX)).abs();
        final penRight = (halfX - lx).abs();
        final penBack = (lz - minZ).abs();
        final penFront = (maxZ - lz).abs();

        var resolvedLx = lx;
        var resolvedLz = lz;
        final minPen = math.min(
          math.min(penLeft, penRight),
          math.min(penBack, penFront),
        );
        if (minPen == penLeft) {
          resolvedLx = -halfX;
        } else if (minPen == penRight) {
          resolvedLx = halfX;
        } else if (minPen == penBack) {
          resolvedLz = minZ;
        } else {
          resolvedLz = maxZ;
        }

        // Transform back to world space
        px = hut.x + resolvedLx * cosY + resolvedLz * sinY;
        pz = hut.z - resolvedLx * sinY + resolvedLz * cosY;
      }
    }

    // 2. Coconut Palm Tree Trunks (Base cylinder + lower curved trunk segment)
    for (var i = 0; i < palmPlacements.length; i++) {
      final palm = palmPlacements[i];
      // Lower trunk leans slightly toward local (+0.18, +0.08) at Dash's height
      final cosY = math.cos(palm.yaw);
      final sinY = math.sin(palm.yaw);
      final trunkX = palm.x + (0.16 * cosY + 0.06 * sinY) * palm.scale;
      final trunkZ = palm.z + (-0.16 * sinY + 0.06 * cosY) * palm.scale;

      final dx = px - trunkX;
      final dz = pz - trunkZ;
      final minR = 0.34 * palm.scale + actorRadius;
      final d2 = dx * dx + dz * dz;
      if (d2 < minR * minR) {
        final d = math.sqrt(d2);
        if (d > 1e-4) {
          px = trunkX + (dx / d) * minR;
          pz = trunkZ + (dz / d) * minR;
        } else {
          px = trunkX + minR;
        }
      }
    }

    // 3. 3D Rock Formations, Coastal Sea Stacks & Scattered Boulders
    for (var i = 0; i < _rockColliders.length; i++) {
      final rock = _rockColliders[i];
      final dx = px - rock.x;
      final dz = pz - rock.z;
      final minR = rock.radius + actorRadius;
      if (dx.abs() > minR || dz.abs() > minR) continue;
      final d2 = dx * dx + dz * dz;
      if (d2 < minR * minR) {
        final d = math.sqrt(d2);
        if (d > 1e-4) {
          px = rock.x + (dx / d) * minR;
          pz = rock.z + (dz / d) * minR;
        } else {
          px = rock.x + minR;
        }
      }
    }

    return vm.Vector2(px, pz);
  }

  /// Clamps a desired horizontal step `nextXZ` so Dash smoothly slides around
  /// trees, rocks, and nipa houses as well as along the shoreline, sandbar edge,
  /// or jetty railing without walking into deep water.
  static vm.Vector2 clampWalkableMove(vm.Vector2 currentXZ, vm.Vector2 nextXZ) {
    final collided = resolveObstacleCollisions(nextXZ);
    if (isWalkable(collided.x, collided.y)) {
      return collided;
    }
    final slideX = resolveObstacleCollisions(
      vm.Vector2(nextXZ.x, currentXZ.y),
    );
    if (isWalkable(slideX.x, slideX.y)) {
      return slideX;
    }
    final slideZ = resolveObstacleCollisions(
      vm.Vector2(currentXZ.x, nextXZ.y),
    );
    if (isWalkable(slideZ.x, slideZ.y)) {
      return slideZ;
    }
    return currentXZ;
  }

  /// Builds the full Once Islas archipelago `MeshData` (`x` in `[-460, 560]`,
  /// `z` in `[-575, 115]`), encoding biome hints in UV coordinates:
  /// - `u`: local rockiness
  /// - `v`: local sandbar weight
  static MeshData buildTerrainMeshData({
    int cols = 230,
    int rows = 210,
  }) {
    const minX = -460.0;
    const maxX = 560.0;
    const minZ = -575.0;
    const maxZ = 115.0;

    final vertexCount = cols * rows;
    final positions = Float32List(vertexCount * 3);
    final normals = Float32List(vertexCount * 3);
    final texCoords = Float32List(vertexCount * 2);
    final indices = <int>[];

    // Precompute height grid for fast central-difference normal calculation
    final heights = Float32List(vertexCount);
    final rockGrid = Float32List(vertexCount);
    final sandbarGrid = Float32List(vertexCount);

    for (var r = 0; r < rows; r++) {
      final tz = r / (rows - 1);
      final z = minZ + tz * (maxZ - minZ);
      for (var c = 0; c < cols; c++) {
        final tx = c / (cols - 1);
        final x = minX + tx * (maxX - minX);
        final sample = sampleTerrain(x, z);
        final idx = r * cols + c;
        heights[idx] = sample.height;
        rockGrid[idx] = sample.rockiness;
        sandbarGrid[idx] = sample.sandbarFactor;
      }
    }

    final stepX = (maxX - minX) / (cols - 1);
    final stepZ = (maxZ - minZ) / (rows - 1);

    var pOut = 0;
    var nOut = 0;
    var uvOut = 0;
    for (var r = 0; r < rows; r++) {
      final tz = r / (rows - 1);
      final z = minZ + tz * (maxZ - minZ);
      final rPrev = math.max(0, r - 1);
      final rNext = math.min(rows - 1, r + 1);

      for (var c = 0; c < cols; c++) {
        final tx = c / (cols - 1);
        final x = minX + tx * (maxX - minX);
        final cPrev = math.max(0, c - 1);
        final cNext = math.min(cols - 1, c + 1);

        final idx = r * cols + c;
        final y = heights[idx];

        positions[pOut++] = x;
        positions[pOut++] = y;
        positions[pOut++] = z;

        final dhdx =
            (heights[r * cols + cNext] - heights[r * cols + cPrev]) /
            ((cNext - cPrev) * stepX);
        final dhdz =
            (heights[rNext * cols + c] - heights[rPrev * cols + c]) /
            ((rNext - rPrev) * stepZ);
        var nx = -dhdx;
        var ny = 1.0;
        var nz = -dhdz;
        final nLen = math.sqrt(nx * nx + ny * ny + nz * nz);
        nx /= nLen;
        ny /= nLen;
        nz /= nLen;

        normals[nOut++] = nx;
        normals[nOut++] = ny;
        normals[nOut++] = nz;

        // Pass local rockiness and sandbar weights in texCoords (used by island_terrain.fmat)
        texCoords[uvOut++] = rockGrid[idx];
        texCoords[uvOut++] = sandbarGrid[idx];
      }
    }

    for (var r = 0; r < rows - 1; r++) {
      for (var c = 0; c < cols - 1; c++) {
        final v00 = r * cols + c;
        final v10 = v00 + 1;
        final v01 = v00 + cols;
        final v11 = v01 + 1;
        indices
          ..add(v00)
          ..add(v01)
          ..add(v10)
          ..add(v10)
          ..add(v01)
          ..add(v11);
      }
    }

    return MeshData.build(
      positions: positions,
      normals: normals,
      texCoords: texCoords,
      indices: indices,
    );
  }

  /// Builds sculptural 3D coastal rock formations, wave-cut limestone/volcanic
  /// ledges, and offshore sea stacks across Once Islas (especially Bisaya-Bisaya,
  /// Simaddang, Baung-Baung, Kabugan, Buh-Buh, and Lampinigin).
  static MeshData buildRockFormationsMeshData() {
    _rockColliders.clear();
    final positions = <double>[];
    final normals = <double>[];
    final texCoords = <double>[];
    final indices = <int>[];

    void addRockStack({
      required double cx,
      required double cz,
      required double baseY,
      required double radiusX,
      required double radiusZ,
      required double height,
      required double terraceFlatness,
      required int seed,
    }) {
      _rockColliders.add((
        x: cx,
        z: cz,
        radius: math.max(radiusX, radiusZ) * 0.80,
      ));
      const segsU = 16;
      const segsV = 9;
      final baseVertex = positions.length ~/ 3;

      final localPos = <vm.Vector3>[];
      for (var iv = 0; iv <= segsV; iv++) {
        final v = iv / segsV; // 0 = base, 1 = top crown
        final phi = v * math.pi * 0.5;
        var profileR = math.cos(phi);
        var profileY = math.sin(phi);

        // Wave-cut terrace steps and slight sea-level wave notch
        if (terraceFlatness > 0.0) {
          final steppedY =
              (profileY * 3.0 - math.sin(profileY * 3.0 * math.pi * 2.0) * 0.22) /
              3.0;
          profileY =
              profileY * (1.0 - terraceFlatness) + steppedY * terraceFlatness;
          // Undercut notch near water line (v ~ 0.15)
          if (v < 0.25) {
            profileR *= 0.88 + 0.12 * (v / 0.25);
          }
        }

        for (var iu = 0; iu <= segsU; iu++) {
          final theta = (iu % segsU) / segsU * math.pi * 2.0;
          final n1 = _noise2(
            math.cos(theta) * 2.2 + seed * 3.1,
            math.sin(theta) * 2.2 + v * 3.5,
          );
          final n2 = _noise2(
            math.cos(theta) * 5.0 - seed * 1.7,
            math.sin(theta) * 5.0 + v * 6.0,
          );
          final radialCrag = 0.72 + 0.38 * n1 + 0.16 * n2;
          final r = profileR * radialCrag;

          final px = cx + math.cos(theta) * radiusX * r;
          final pz = cz + math.sin(theta) * radiusZ * r;
          final py = baseY + height * profileY * (0.90 + 0.15 * n1);
          localPos.add(vm.Vector3(px, py, pz));
        }
      }

      const stride = segsU + 1;
      for (var iv = 0; iv <= segsV; iv++) {
        final ivPrev = math.max(0, iv - 1);
        final ivNext = math.min(segsV, iv + 1);
        for (var iu = 0; iu <= segsU; iu++) {
          final iuPrev = (iu == 0) ? segsU - 1 : iu - 1;
          final iuNext = (iu >= segsU) ? 1 : iu + 1;

          final p = localPos[iv * stride + iu];
          final pL = localPos[iv * stride + iuPrev];
          final pR = localPos[iv * stride + iuNext];
          final pD = localPos[ivPrev * stride + iu];
          final pU = localPos[ivNext * stride + iu];

          final dU = pR - pL;
          final dV = pU - pD;
          var n = dV.cross(dU);
          if (n.length2 < 1e-6) {
            n = vm.Vector3(0.0, 1.0, 0.0);
          } else {
            n.normalize();
          }

          positions
            ..add(p.x)
            ..add(p.y)
            ..add(p.z);
          normals
            ..add(n.x)
            ..add(n.y)
            ..add(n.z);
          // Mark rockiness = 1.0, sandbar = 0.0 for island_terrain.fmat
          texCoords
            ..add(1.0)
            ..add(0.0);
        }
      }

      for (var iv = 0; iv < segsV; iv++) {
        for (var iu = 0; iu < segsU; iu++) {
          final v00 = baseVertex + iv * stride + iu;
          final v10 = v00 + 1;
          final v01 = v00 + stride;
          final v11 = v01 + 1;
          indices
            ..add(v00)
            ..add(v01)
            ..add(v10)
            ..add(v10)
            ..add(v01)
            ..add(v11);
        }
      }
    }

    // 1. Bisaya-Bisaya iconic wave-cut rock terraces, cliff buttresses & offshore sea stacks
    final bisayaRocks = <({
      double x,
      double z,
      double rx,
      double rz,
      double h,
      double terrace,
    })>[
      (x: 412.0, z: -66.0, rx: 16.5, rz: 12.5, h: 4.8, terrace: 0.85),
      (x: 388.0, z: -86.0, rx: 12.0, rz: 10.5, h: 8.4, terrace: 0.45),
      (x: 368.0, z: -102.0, rx: 8.5, rz: 7.5, h: 10.6, terrace: 0.25),
      (x: 495.0, z: -10.0, rx: 18.0, rz: 14.5, h: 13.5, terrace: 0.55),
      (x: 478.0, z: 22.0, rx: 15.5, rz: 12.0, h: 8.8, terrace: 0.75),
      (x: 428.0, z: -78.0, rx: 13.5, rz: 9.8, h: 3.6, terrace: 0.92),
    ];
    for (var i = 0; i < bisayaRocks.length; i++) {
      final r = bisayaRocks[i];
      addRockStack(
        cx: r.x,
        cz: r.z,
        baseY: -0.65,
        radiusX: r.rx,
        radiusZ: r.rz,
        height: r.h,
        terraceFlatness: r.terrace,
        seed: 100 + i,
      );
    }

    // 2. Simaddang wave-cut ochre rock shelves & sea stacks
    final simaddangRocks = <({
      double x,
      double z,
      double rx,
      double rz,
      double h,
      double terrace,
    })>[
      (x: 102.0, z: 34.0, rx: 14.0, rz: 11.0, h: 4.2, terrace: 0.88),
      (x: 172.0, z: 12.0, rx: 12.5, rz: 9.8, h: 7.6, terrace: 0.60),
      (x: 188.0, z: -14.0, rx: 8.5, rz: 7.5, h: 6.4, terrace: 0.40),
    ];
    for (var i = 0; i < simaddangRocks.length; i++) {
      final r = simaddangRocks[i];
      addRockStack(
        cx: r.x,
        cz: r.z,
        baseY: -0.55,
        radiusX: r.rx,
        radiusZ: r.rz,
        height: r.h,
        terraceFlatness: r.terrace,
        seed: 200 + i,
      );
    }

    // 3. Baung-Baung, Buh-Buh, Kabugan, Sallangan & Lampinigin coastal rock formations
    final archipelagoRocks = <({
      double x,
      double z,
      double rx,
      double rz,
      double h,
      double terrace,
    })>[
      // Sallangan eastern rocky point (visible right from spawn!)
      (x: 36.0, z: -10.0, rx: 11.5, rz: 8.8, h: 3.8, terrace: 0.85),
      (x: 45.0, z: -20.0, rx: 7.2, rz: 6.8, h: 5.8, terrace: 0.45),
      // Baguias western rock outcrop
      (x: -36.0, z: -148.0, rx: 10.5, rz: 8.2, h: 4.4, terrace: 0.78),
      // Baung-Baung headland cliffs
      (x: 324.0, z: -134.0, rx: 15.0, rz: 12.0, h: 9.8, terrace: 0.65),
      (x: 386.0, z: -98.0, rx: 13.0, rz: 11.5, h: 7.8, terrace: 0.72),
      // Buh-Buh tidal rock shelf
      (x: 274.0, z: -64.0, rx: 13.0, rz: 10.0, h: 5.2, terrace: 0.82),
      // Kabugan western sea cliffs & stacks
      (x: -242.0, z: -358.0, rx: 19.5, rz: 15.0, h: 12.8, terrace: 0.55),
      (x: -264.0, z: -332.0, rx: 10.5, rz: 9.5, h: 9.5, terrace: 0.35),
      (x: -134.0, z: -386.0, rx: 14.5, rz: 11.5, h: 5.2, terrace: 0.85),
      // Sirommon western rock point framing the crescent sandbar
      (x: -18.0, z: -454.0, rx: 13.0, rz: 10.5, h: 6.2, terrace: 0.75),
      // Lampinigin outer gulf sea stack
      (x: -282.0, z: -502.0, rx: 12.5, rz: 10.0, h: 7.6, terrace: 0.68),
    ];
    for (var i = 0; i < archipelagoRocks.length; i++) {
      final r = archipelagoRocks[i];
      addRockStack(
        cx: r.x,
        cz: r.z,
        baseY: -0.60,
        radiusX: r.rx,
        radiusZ: r.rz,
        height: r.h,
        terraceFlatness: r.terrace,
        seed: 300 + i,
      );
    }

    // 4. Hundreds of varied random rocks, flat tidal slabs, angular boulders,
    // tilted rock shards, and cobble clusters across island interiors, shores, and sandbars
    void addVariedRock({
      required double cx,
      required double cz,
      required double baseY,
      required double rx,
      required double rz,
      required double height,
      required int formType, // 0=angular boulder, 1=flat slab, 2=rounded cobble, 3=tilted shard
      required double yaw,
      required double tiltX,
      required double tiltZ,
      required int seed,
    }) {
      // Register solid collision circle for all rocks & boulders above 18cm height
      if (height >= 0.18) {
        _rockColliders.add((
          x: cx,
          z: cz,
          radius: math.max(rx, rz) * 0.78,
        ));
      }
      const segsU = 8;
      const segsV = 5;
      final baseVertex = positions.length ~/ 3;
      final cosY = math.cos(yaw);
      final sinY = math.sin(yaw);

      final localPos = <vm.Vector3>[];
      for (var iv = 0; iv <= segsV; iv++) {
        final v = iv / segsV;
        final phi = v * math.pi * 0.5;
        var profileR = math.cos(phi);
        var profileY = math.sin(phi);

        if (formType == 1) {
          // Flat wave-worn shore/sandbar slab stone
          profileY = math.pow(profileY, 0.52).toDouble();
          if (v > 0.65) {
            profileY = 0.82 + (v - 0.65) * 0.35;
          }
        } else if (formType == 3) {
          // Pointed/tilted jagged outcrop shard
          profileR = math.pow(1.0 - v * 0.88, 0.85).toDouble();
          profileY = v;
        }

        for (var iu = 0; iu <= segsU; iu++) {
          final theta = (iu % segsU) / segsU * math.pi * 2.0;
          final n = _noise2(
            math.cos(theta) * 1.9 + seed * 4.3,
            math.sin(theta) * 1.9 + v * 2.8,
          );
          final crag = (formType == 2)
              ? (0.85 + 0.22 * n) // smoother rounded cobble
              : (0.64 + 0.56 * n); // craggy faceted boulder/shard

          var lx = math.cos(theta) * rx * profileR * crag;
          var lz = math.sin(theta) * rz * profileR * crag;
          var ly = height * profileY * (0.86 + 0.24 * n);

          // Apply shard/boulder tilt
          lx += ly * tiltX;
          lz += ly * tiltZ;

          // Rotate by yaw and translate to world (cx, baseY, cz)
          final wx = cx + lx * cosY - lz * sinY;
          final wz = cz + lx * sinY + lz * cosY;
          final wy = baseY + ly;
          localPos.add(vm.Vector3(wx, wy, wz));
        }
      }

      const stride = segsU + 1;
      for (var iv = 0; iv <= segsV; iv++) {
        final ivPrev = math.max(0, iv - 1);
        final ivNext = math.min(segsV, iv + 1);
        for (var iu = 0; iu <= segsU; iu++) {
          final iuPrev = (iu == 0) ? segsU - 1 : iu - 1;
          final iuNext = (iu >= segsU) ? 1 : iu + 1;

          final p = localPos[iv * stride + iu];
          final pL = localPos[iv * stride + iuPrev];
          final pR = localPos[iv * stride + iuNext];
          final pD = localPos[ivPrev * stride + iu];
          final pU = localPos[ivNext * stride + iu];

          var n = (pU - pD).cross(pR - pL);
          if (n.length2 < 1e-6) {
            n = vm.Vector3(0.0, 1.0, 0.0);
          } else {
            n.normalize();
          }

          positions
            ..add(p.x)
            ..add(p.y)
            ..add(p.z);
          normals
            ..add(n.x)
            ..add(n.y)
            ..add(n.z);
          texCoords
            ..add(1.0)
            ..add(0.0);
        }
      }

      for (var iv = 0; iv < segsV; iv++) {
        for (var iu = 0; iu < segsU; iu++) {
          final v00 = baseVertex + iv * stride + iu;
          final v10 = v00 + 1;
          final v01 = v00 + stride;
          final v11 = v01 + 1;
          indices
            ..add(v00)
            ..add(v01)
            ..add(v10)
            ..add(v10)
            ..add(v01)
            ..add(v11);
        }
      }
    }

    // Scatter varied rocks across all 11 islands (interiors + beaches + rocky shores)
    var rockSeed = 500;
    for (final isla in islas) {
      final count = (isla.id == 1) ? 38 : (22 + (isla.rockiness * 18).round());
      for (var k = 0; k < count; k++) {
        rockSeed++;
        final h1 = _hash2(isla.id * 37 + k, rockSeed);
        final h2 = _hash2(rockSeed, k * 73 + isla.id);
        final h3 = _hash2(k * 19, rockSeed * 13);
        final h4 = _hash2(rockSeed * 29, k * 41);

        // Place 65% along the beach/shoreline ring (0.65..1.18 radius) and 35% on island interior
        final isShore = (k % 3 != 0);
        final radialFrac = isShore
            ? (0.68 + h1 * 0.48)
            : (0.18 + h1 * 0.52);
        final angle = h2 * math.pi * 2.0;

        final wx = isla.centerX + math.cos(angle) * isla.radiusX * radialFrac;
        final wz = isla.centerZ + math.sin(angle) * isla.radiusZ * radialFrac;

        // Keep the wooden jetty plank corridor and exact (0, 7.5) spawn clear
        if (isla.id == 1) {
          if (wx.abs() < 2.6 && wz < -15.0) continue;
          if ((wx * wx + (wz - 7.5) * (wz - 7.5)) < 4.5) continue;
        }

        final groundH = sampleSandHeight(wx, wz);
        if (groundH < -0.65) continue;

        final formType = isShore ? (k % 4) : ((k % 3 == 0) ? 3 : 0);
        final sizeScale = 0.28 + math.pow(h3, 1.6) * 1.45;
        final rx = sizeScale * (0.75 + 0.55 * h4);
        final rz = sizeScale * (0.70 + 0.60 * (1.0 - h4));
        final height = (formType == 1)
            ? sizeScale * (0.24 + 0.22 * h1) // flat tidal slab
            : ((formType == 3)
                  ? sizeScale * (0.75 + 0.65 * h2) // tall jagged shard
                  : sizeScale * (0.45 + 0.42 * h1));

        addVariedRock(
          cx: wx,
          cz: wz,
          baseY: groundH - 0.08,
          rx: rx,
          rz: rz,
          height: height,
          formType: formType,
          yaw: h3 * math.pi * 2.0,
          tiltX: (h1 - 0.5) * 0.36,
          tiltZ: (h2 - 0.5) * 0.36,
          seed: rockSeed,
        );

        // Often spawn 1-2 smaller companion cobbles/pebbles right beside larger boulders
        if (sizeScale > 0.72) {
          for (var c = 0; c < 2; c++) {
            final cAng = angle + (c == 0 ? 0.6 : -0.7);
            final cDist = rx * (0.85 + 0.35 * c);
            final cx2 = wx + math.cos(cAng) * cDist;
            final cz2 = wz + math.sin(cAng) * cDist;
            final cy2 = sampleSandHeight(cx2, cz2);
            if (cy2 >= -0.60) {
              addVariedRock(
                cx: cx2,
                cz: cz2,
                baseY: cy2 - 0.05,
                rx: rx * (0.35 + 0.12 * c),
                rz: rz * (0.38 + 0.10 * c),
                height: height * (0.36 + 0.10 * c),
                formType: (c == 0) ? 2 : 1,
                yaw: (h4 + c * 1.2) * math.pi,
                tiltX: 0.1,
                tiltZ: -0.1,
                seed: rockSeed + 1000 + c,
              );
            }
          }
        }
      }
    }

    // Scatter wave-worn slab stones, tidal boulders & coral rocks along every sandbar spit!
    for (var sIdx = 0; sIdx < _spitsAndShelves.length; sIdx++) {
      final spit = _spitsAndShelves[sIdx];
      final rockCount = spit.isRockyShelf ? 18 : 12;
      for (var k = 0; k < rockCount; k++) {
        rockSeed++;
        final h1 = _hash2(sIdx * 53 + k, rockSeed);
        final h2 = _hash2(rockSeed, sIdx * 29 + k);
        final h3 = _hash2(k * 67, rockSeed);

        final u = 0.08 + 0.86 * (k / rockCount + (h1 - 0.5) * 0.06).clamp(0.0, 1.0);
        final axisX = spit.ax + (spit.bx - spit.ax) * u;
        final axisZ = spit.az + (spit.bz - spit.az) * u;
        final dx = spit.bx - spit.ax;
        final dz = spit.bz - spit.az;
        final len = math.max(1.0, math.sqrt(dx * dx + dz * dz));
        final perpX = -dz / len;
        final perpZ = dx / len;

        // Place along the sandbar spine and wet tidal edges
        final lateral = (h2 - 0.5) * spit.width * 1.15;
        final wx = axisX + perpX * lateral;
        final wz = axisZ + perpZ * lateral;
        final groundH = sampleSandHeight(wx, wz);
        if (groundH < -0.55) continue;

        final isSlab = !spit.isRockyShelf && (k % 2 == 0);
        final scale = spit.isRockyShelf
            ? (0.55 + h3 * 1.35)
            : (0.30 + h3 * 0.85);
        addVariedRock(
          cx: wx,
          cz: wz,
          baseY: groundH - 0.06,
          rx: scale * (0.85 + 0.45 * h1),
          rz: scale * (0.75 + 0.45 * h2),
          height: isSlab ? scale * 0.28 : scale * (0.48 + 0.35 * h3),
          formType: isSlab ? 1 : (k % 4),
          yaw: h1 * math.pi * 2.0,
          tiltX: (h2 - 0.5) * 0.25,
          tiltZ: (h3 - 0.5) * 0.25,
          seed: rockSeed,
        );
      }
    }

    return MeshData.build(
      positions: Float32List.fromList(positions),
      normals: Float32List.fromList(normals),
      texCoords: Float32List.fromList(texCoords),
      indices: indices,
    );
  }

  /// The distant mountain ring split into angular sectors so the camera (which
  /// sits at the ring's centre) is never inside any one mesh's bounds.
  static List<MeshData> buildDistantMountainSectors({int sectors = 12}) {
    final full = buildDistantMountainsMeshData();
    final pos = full.positions;
    final nor = full.normals!;
    final idx = full.indices!;
    const cx = 45.0;
    const cz = -225.0;
    final perSector = List<List<int>>.generate(sectors, (_) => <int>[]);
    for (var t = 0; t + 2 < idx.length; t += 3) {
      final a = idx[t];
      final b = idx[t + 1];
      final c = idx[t + 2];
      final x = (pos[a * 3] + pos[b * 3] + pos[c * 3]) / 3.0 - cx;
      final z = (pos[a * 3 + 2] + pos[b * 3 + 2] + pos[c * 3 + 2]) / 3.0 - cz;
      var ang = math.atan2(z, x);
      if (ang < 0) ang += 2.0 * math.pi;
      final s = (ang / (2.0 * math.pi) * sectors).floor() % sectors;
      perSector[s].addAll(<int>[a, b, c]);
    }
    final out = <MeshData>[];
    for (final tris in perSector) {
      if (tris.isEmpty) continue;
      final remap = <int, int>{};
      final p = <double>[];
      final n = <double>[];
      final ids = <int>[];
      for (final v in tris) {
        var k = remap[v];
        if (k == null) {
          k = remap.length;
          remap[v] = k;
          p.addAll(<double>[pos[v * 3], pos[v * 3 + 1], pos[v * 3 + 2]]);
          n.addAll(<double>[nor[v * 3], nor[v * 3 + 1], nor[v * 3 + 2]]);
        }
        ids.add(k);
      }
      out.add(
        MeshData.build(
          positions: Float32List.fromList(p),
          normals: Float32List.fromList(n),
          indices: ids,
        ),
      );
    }
    return out;
  }

  /// Builds a 3D ring of distant mountain range silhouettes surrounding the outer
  /// Once Islas horizon (`radius 415m .. 485m`, peaks up to `+68m`), representing
  /// the Zamboanga Peninsula coastal cordillera and Basilan Strait peaks.
  static MeshData buildDistantMountainsMeshData() {
    const azSegments = 160;
    const radSegments = 6;
    const centerX = 45.0;
    const centerZ = -225.0;
    const innerR = 545.0;
    const outerR = 640.0;

    // Sunset sun direction azimuth so we leave an open ocean strait directly
    // beneath the low setting sun disk while framing it with mountain headlands
    final sunAz = math.atan2(-0.936, -0.32);

    final positions = <double>[];
    final normals = <double>[];
    final indices = <int>[];

    final gridPos = <vm.Vector3>[];
    for (var ir = 0; ir <= radSegments; ir++) {
      final vr = ir / radSegments; // 0 = inner shore, 1 = outer horizon foothills
      // Mountain cross-section rises to a sharp ridge crest at vr ~ 0.52
      final ridgeCross = math.sin(vr * math.pi);
      final crossProfile = math.pow(ridgeCross, 1.35).toDouble();

      for (var ia = 0; ia <= azSegments; ia++) {
        final theta = (ia % azSegments) / azSegments * math.pi * 2.0;
        final cosDiff = math.cos(theta - sunAz);
        // Wide open ocean horizon strait around the half-setting sun disk
        final sunGap = ((0.55 - cosDiff) / 0.45).clamp(0.0, 1.0);
        final smoothGap = sunGap * sunGap * (3.0 - 2.0 * sunGap);

        final n1 = 1.0 - (math.sin(theta * 4.0 + 0.8)).abs();
        final n2 = 1.0 - (math.cos(theta * 9.0 - 1.4)).abs();
        final n3 = 1.0 - (math.sin(theta * 19.0 + 2.6)).abs();
        final chain = (0.55 +
                0.35 * math.sin(theta * 2.0 + 0.5) +
                0.25 * math.cos(theta * 3.0 - 1.1))
            .clamp(0.20, 1.0);

        final peakH =
            64.0 * chain * (0.48 * n1 * n1 + 0.34 * n2 + 0.18 * n3) * smoothGap;
        final r = innerR +
            vr * (outerR - innerR) +
            math.sin(theta * 7.0 + vr * 3.0) * 8.0;
        final px = centerX + math.cos(theta) * r;
        final pz = centerZ + math.sin(theta) * r;
        final py = -4.5 + (peakH + 2.0) * crossProfile * smoothGap;
        gridPos.add(vm.Vector3(px, py, pz));
      }
    }

    const stride = azSegments + 1;
    for (var ir = 0; ir <= radSegments; ir++) {
      final irPrev = math.max(0, ir - 1);
      final irNext = math.min(radSegments, ir + 1);
      for (var ia = 0; ia <= azSegments; ia++) {
        final iaPrev = (ia == 0) ? azSegments - 1 : ia - 1;
        final iaNext = (ia >= azSegments) ? 1 : ia + 1;

        final p = gridPos[ir * stride + ia];
        final pL = gridPos[ir * stride + iaPrev];
        final pR = gridPos[ir * stride + iaNext];
        final pIn = gridPos[irPrev * stride + ia];
        final pOut = gridPos[irNext * stride + ia];

        var n = (pOut - pIn).cross(pR - pL);
        if (n.length2 < 1e-6) {
          n = vm.Vector3(0.0, 1.0, 0.0);
        } else {
          n.normalize();
        }
        positions
          ..add(p.x)
          ..add(p.y)
          ..add(p.z);
        normals
          ..add(n.x)
          ..add(n.y)
          ..add(n.z);
      }
    }

    for (var ir = 0; ir < radSegments; ir++) {
      for (var ia = 0; ia < azSegments; ia++) {
        final v00 = ir * stride + ia;
        final v10 = v00 + 1;
        final v01 = v00 + stride;
        final v11 = v01 + 1;
        indices
          ..add(v00)
          ..add(v01)
          ..add(v10)
          ..add(v10)
          ..add(v01)
          ..add(v11);
      }
    }

    return MeshData.build(
      positions: Float32List.fromList(positions),
      normals: Float32List.fromList(normals),
      indices: indices,
    );
  }

  /// Builds a single batched 3D mesh of ~1,400 small popping grass tufts &
  /// coastal dune sedge blades (`14 cm .. 32 cm` tall) scattered across the
  /// interiors and upper beach berms of all 11 islands and dry sandbar crowns.
  static MeshData buildSmallGrassTuftsMeshData() {
    final positions = <double>[];
    final normals = <double>[];
    final indices = <int>[];

    void addGrassTuft({
      required double cx,
      required double cy,
      required double cz,
      required double bladeHeight,
      required int bladeCount,
      required int seed,
    }) {
      for (var b = 0; b < bladeCount; b++) {
        final h1 = _hash2(seed + b * 17, b * 31);
        final h2 = _hash2(b * 43, seed + b * 19);
        final angle = (b / bladeCount) * math.pi * 2.0 + (h1 - 0.5) * 0.55;
        final dirX = math.cos(angle);
        final dirZ = math.sin(angle);
        final perpX = -dirZ;
        final perpZ = dirX;

        final h = bladeHeight * (0.72 + 0.50 * h2);
        final halfBaseW = 0.032 + 0.016 * h1;
        final leanOut = h * (0.36 + 0.34 * h1);
        final rootOffset = 0.035 * h2;

        final bx = cx + dirX * rootOffset;
        final bz = cz + dirZ * rootOffset;
        final by = cy - 0.02;

        // 3-vertex tapered grass blade triangle (base-left, base-right, arching tip)
        final v0x = bx - perpX * halfBaseW;
        final v0y = by;
        final v0z = bz - perpZ * halfBaseW;

        final v1x = bx + perpX * halfBaseW;
        final v1y = by;
        final v1z = bz + perpZ * halfBaseW;

        final v2x = bx + dirX * leanOut;
        final v2y = by + h;
        final v2z = bz + dirZ * leanOut;

        // Upward-tilted blade normal so sunset light catches every grass tuft
        final nx = dirX * 0.35;
        const ny = 0.93;
        final nz = dirZ * 0.35;

        final baseIdx = positions.length ~/ 3;
        positions
          ..add(v0x)
          ..add(v0y)
          ..add(v0z)
          ..add(v1x)
          ..add(v1y)
          ..add(v1z)
          ..add(v2x)
          ..add(v2y)
          ..add(v2z);
        for (var k = 0; k < 3; k++) {
          normals
            ..add(nx)
            ..add(ny)
            ..add(nz);
        }
        indices
          ..add(baseIdx)
          ..add(baseIdx + 1)
          ..add(baseIdx + 2);
      }
    }

    var grassSeed = 9000;
    for (final isla in islas) {
      // Dense coverage on Sallangan (spawn island) plus all other 10 islands
      final tuftCount = (isla.id == 1) ? 220 : 115;
      for (var k = 0; k < tuftCount; k++) {
        grassSeed++;
        final h1 = _hash2(isla.id * 97 + k, grassSeed);
        final h2 = _hash2(grassSeed, k * 59 + isla.id);
        final h3 = _hash2(k * 83, grassSeed * 7);

        // Concentrate tufts from upper sandy beach edge (0.20..0.92 radius) across the interior
        final rFrac = math.sqrt(h1) * 0.90;
        final angle = h2 * math.pi * 2.0;

        final wx = isla.centerX + math.cos(angle) * isla.radiusX * rFrac;
        final wz = isla.centerZ + math.sin(angle) * isla.radiusZ * rFrac;

        final sample = sampleTerrain(wx, wz);
        // Only grow grass on elevated island interior hills (never on sandbars or sandy beaches)
        if (sample.height < 0.88 || sample.sandbarFactor > 0.15) continue;

        // Small popping grass height: 14 cm to 28 cm
        final bladeH = 0.14 + 0.14 * h3;
        final blades = 4 + (k % 3);

        addGrassTuft(
          cx: wx,
          cy: sample.height,
          cz: wz,
          bladeHeight: bladeH,
          bladeCount: blades,
          seed: grassSeed,
        );
      }
    }

    return MeshData.build(
      positions: Float32List.fromList(positions),
      normals: Float32List.fromList(normals),
      indices: indices,
    );
  }
}
