import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import 'island_terrain.dart';

class _SandFootprint {
  _SandFootprint({
    required this.x,
    required this.z,
    required this.yaw,
    required this.isLeft,
    required this.normal,
    required this.birthTime,
  });

  final double x;
  final double z;
  final double yaw;
  final bool isLeft;
  final vm.Vector3 normal;
  final double birthTime;
}

class _ShoreRippleRing {
  _ShoreRippleRing({
    required this.x,
    required this.y,
    required this.z,
    required this.birthTime,
    required this.maxRadius,
    required this.duration,
  });

  final double x;
  final double y;
  final double z;
  final double birthTime;
  final double maxRadius;
  final double duration;
}

class _WaterSplashDroplet {
  _WaterSplashDroplet({
    required this.x,
    required this.y,
    required this.z,
    required this.vx,
    required this.vy,
    required this.vz,
    required this.size,
    required this.birthTime,
    required this.duration,
  });

  double x;
  double y;
  double z;
  final double vx;
  double vy;
  final double vz;
  final double size;
  final double birthTime;
  final double duration;
}

class _BeachStarfish {
  const _BeachStarfish({
    required this.x,
    required this.z,
    required this.yaw,
    required this.radius,
    required this.thickness,
    required this.armCurl,
    required this.paletteIndex,
  });

  final double x;
  final double z;
  final double yaw;
  final double radius;
  final double thickness;
  final double armCurl;

  /// `0` = Sunset Coral-Orange Starfish, `1` = Tropical Blue Linckia / Cushion Starfish.
  final int paletteIndex;
}

class _BeachCrab {
  _BeachCrab({
    required this.homeX,
    required this.homeZ,
    required this.x,
    required this.z,
    required this.facingYaw,
    required this.scale,
    required this.crawlSpeed,
    required this.roamRadius,
    required this.phaseOffset,
  });

  final double homeX;
  final double homeZ;
  double x;
  double z;
  double facingYaw;
  final double scale;
  final double crawlSpeed;
  final double roamRadius;
  final double phaseOffset;

  double legPhase = 0.0;
  double stateTimer = 0.0;
  bool isScuttling = true;

  /// `+1.0` = scuttling sideways right (`+localX`), `-1.0` = scuttling sideways left (`-localX`).
  double lateralDir = 1.0;
}

/// Renders Dash's 3-toed webbed bird footprints on sandy beaches/sandbars,
/// small water splashes + concentric expanding ripple rings when walking in
/// shallow shoreline water, plus tropical marine beach life (3D 5-armed
/// starfishes resting on the sand and animated beach crabs scuttling sideways).
class DashGroundEffects {
  static const int _maxFootprints = 72;
  static const double _footprintLifetime = 16.0;

  final List<_SandFootprint> _footprints = <_SandFootprint>[];
  final List<_ShoreRippleRing> _ripples = <_ShoreRippleRing>[];
  final List<_WaterSplashDroplet> _droplets = <_WaterSplashDroplet>[];
  final List<_BeachStarfish> _starfishes = <_BeachStarfish>[];
  final List<_BeachCrab> _crabs = <_BeachCrab>[];
  final math.Random _rng = math.Random(42);

  MeshGeometry? _footprintGeo;
  MeshGeometry? _waterEffectGeo;
  MeshGeometry? _crabGeo;
  PhysicallyBasedMaterial? _footprintMat;
  PhysicallyBasedMaterial? _waterEffectMat;
  PhysicallyBasedMaterial? _coralStarfishMat;
  PhysicallyBasedMaterial? _blueStarfishMat;
  PhysicallyBasedMaterial? _crabMat;

  double _currentTime = 0.0;
  bool _footprintsDirty = false;

  void attachToScene(Scene scene) {
    final fpGeo = MeshGeometry.fromMeshData(
      _buildEmptyMeshData(),
      storage: GeometryStorage.updatable,
    );
    final fpMat = PhysicallyBasedMaterial()
      ..baseColorFactor = vm.Vector4(0.54, 0.39, 0.22, 1.0)
      ..emissiveFactor = vm.Vector4(0.18, 0.13, 0.07, 1.0)
      ..roughnessFactor = 0.92
      ..metallicFactor = 0.0
      ..doubleSided = true;
    _footprintGeo = fpGeo;
    _footprintMat = fpMat;

    final fpNode = Node(
      name: 'dash_sand_footprints',
      mesh: Mesh(fpGeo, fpMat),
    )
      ..frustumCulled = false
      ..shadowCastingMode = ShadowCastingMode.off;
    scene.add(fpNode);

    final waterGeo = MeshGeometry.fromMeshData(
      _buildEmptyMeshData(),
      storage: GeometryStorage.updatable,
    );
    final waterMat = PhysicallyBasedMaterial()
      ..baseColorFactor = vm.Vector4(0.88, 0.97, 1.0, 0.82)
      ..emissiveFactor = vm.Vector4(0.52, 0.72, 0.80, 1.0)
      ..roughnessFactor = 0.22
      ..metallicFactor = 0.0
      ..alphaMode = AlphaMode.blend
      ..doubleSided = true;
    _waterEffectGeo = waterGeo;
    _waterEffectMat = waterMat;

    final waterNode = Node(
      name: 'dash_shore_splashes_and_ripples',
      mesh: Mesh(waterGeo, waterMat),
    )
      ..frustumCulled = false
      ..shadowCastingMode = ShadowCastingMode.off;
    scene.add(waterNode);

    // 3. Populate & attach 3D Tropical Beach Starfishes (Coral-Orange & Blue Linckia)
    //    and Animated Crawling Beach Crabs across all 11 islands & sandbars
    _populateBeachMarineLife(scene);
  }

  /// Updates footprint/splash/marine colors for Sunset vs Daylight (`dayMix` in `0..1`).
  void updateAtmosphere(double dayMix) {
    _footprintMat
      ?..baseColorFactor = vm.Vector4(
        0.48 + (0.58 - 0.48) * dayMix,
        0.32 + (0.43 - 0.32) * dayMix,
        0.22 + (0.23 - 0.22) * dayMix,
        1.0,
      )
      ..emissiveFactor = vm.Vector4(
        0.06 + (0.24 - 0.06) * dayMix,
        0.04 + (0.17 - 0.04) * dayMix,
        0.03 + (0.09 - 0.03) * dayMix,
        1.0,
      );

    _waterEffectMat
      ?..baseColorFactor = vm.Vector4(
        0.96 + (0.88 - 0.96) * dayMix,
        0.78 + (0.98 - 0.78) * dayMix,
        0.72 + (1.00 - 0.72) * dayMix,
        0.82,
      )
      ..emissiveFactor = vm.Vector4(
        0.45 + (0.55 - 0.45) * dayMix,
        0.32 + (0.76 - 0.32) * dayMix,
        0.28 + (0.84 - 0.28) * dayMix,
        1.0,
      );

    _coralStarfishMat?.emissiveFactor = vm.Vector4(
      0.14 + (0.44 - 0.14) * dayMix,
      0.04 + (0.14 - 0.04) * dayMix,
      0.02 + (0.06 - 0.02) * dayMix,
      1.0,
    );
    _blueStarfishMat?.emissiveFactor = vm.Vector4(
      0.04 + (0.10 - 0.04) * dayMix,
      0.11 + (0.34 - 0.11) * dayMix,
      0.18 + (0.52 - 0.18) * dayMix,
      1.0,
    );
    _crabMat?.emissiveFactor = vm.Vector4(
      0.15 + (0.46 - 0.15) * dayMix,
      0.05 + (0.15 - 0.05) * dayMix,
      0.02 + (0.07 - 0.02) * dayMix,
      1.0,
    );
  }

  /// Records a Left or Right Dash footplant at `(footX, footY, footZ)`.
  void onDashFootstep({
    required double footX,
    required double footY,
    required double footZ,
    required double yaw,
    required bool isLeft,
    required vm.Vector3 groundNormal,
  }) {
    if (IslandTerrain.isOnJetty(footX, footZ)) return;

    final sample = IslandTerrain.sampleTerrain(footX, footZ);

    // 1. Place a 3-toed webbed Dash footprint on sandy beaches, dunes, and sandbars
    if (footY >= -0.08 && footY <= 2.25 && sample.rockiness < 0.65) {
      if (_footprints.length >= _maxFootprints) {
        _footprints.removeAt(0);
      }
      _footprints.add(
        _SandFootprint(
          x: footX,
          z: footZ,
          yaw: yaw,
          isLeft: isLeft,
          normal: groundNormal,
          birthTime: _currentTime,
        ),
      );
      _footprintsDirty = true;
    }

    // 2. Spawn shore water ripples & small droplet splashes when stepping in shallow water / wave-wash
    if (footY <= 0.44) {
      final waterY = math.max(0.025, footY + 0.020);
      _ripples.add(
        _ShoreRippleRing(
          x: footX,
          y: waterY,
          z: footZ,
          birthTime: _currentTime,
          maxRadius: 0.72,
          duration: 1.05,
        ),
      );

      // Spawn 7 small jumping water droplets arcing outward from Dash's webbed foot
      final fwdX = -math.sin(yaw);
      final fwdZ = -math.cos(yaw);
      for (var i = 0; i < 7; i++) {
        final angle = (i / 7.0) * math.pi * 2.0 + (_rng.nextDouble() - 0.5) * 0.5;
        final speedH = 0.38 + _rng.nextDouble() * 0.55;
        final vx = math.cos(angle) * speedH + fwdX * 0.25;
        final vz = math.sin(angle) * speedH + fwdZ * 0.25;
        final vy = 0.95 + _rng.nextDouble() * 0.75;
        _droplets.add(
          _WaterSplashDroplet(
            x: footX + math.cos(angle) * 0.06,
            y: waterY + 0.03,
            z: footZ + math.sin(angle) * 0.06,
            vx: vx,
            vy: vy,
            vz: vz,
            size: 0.024 + _rng.nextDouble() * 0.016,
            birthTime: _currentTime,
            duration: 0.36 + _rng.nextDouble() * 0.14,
          ),
        );
      }
    }
  }

  void update(double dt, double elapsedSeconds) {
    _currentTime = elapsedSeconds;

    // Expire old footprints or shrink aging ones
    final hadExpired = _footprints.isNotEmpty &&
        (_currentTime - _footprints.first.birthTime) > _footprintLifetime;
    if (hadExpired) {
      _footprints.removeWhere(
        (fp) => (_currentTime - fp.birthTime) > _footprintLifetime,
      );
      _footprintsDirty = true;
    }

    // Rebuild footprint mesh when a new step is added or old ones fade
    if (_footprintsDirty || _footprints.isNotEmpty) {
      _footprintGeo?.applyMeshData(_buildFootprintsMeshData());
      _footprintsDirty = false;
    }

    // Advance shore ripples & splash droplets
    _ripples.removeWhere((r) => (_currentTime - r.birthTime) >= r.duration);
    _droplets.removeWhere((d) => (_currentTime - d.birthTime) >= d.duration);

    for (var i = 0; i < _droplets.length; i++) {
      final d = _droplets[i];
      d.x += d.vx * dt;
      d.y += d.vy * dt;
      d.z += d.vz * dt;
      d.vy -= 4.8 * dt; // Gravity
    }

    _waterEffectGeo?.applyMeshData(_buildWaterEffectsMeshData());

    // Advance beach crabs crawling sideways along the sandy beaches
    _updateBeachCrabs(dt);
    if (_crabs.isNotEmpty) {
      _crabGeo?.applyMeshData(_buildCrawlingCrabsMeshData());
    }
  }

  /// Builds the batched 3D mesh of Dash's 3-toed webbed bird footprints on the sand.
  MeshData _buildFootprintsMeshData() {
    if (_footprints.isEmpty) {
      return _buildEmptyMeshData();
    }

    final positions = <double>[];
    final normals = <double>[];
    final indices = <int>[];

    // Dash faces (-sin(yaw), 0, -cos(yaw)) and has 3 splaying front webbed toes + heel pad
    const toeAngles = <double>[-0.46, 0.0, 0.46];
    const toeLengths = <double>[0.105, 0.132, 0.105];

    for (var i = 0; i < _footprints.length; i++) {
      final fp = _footprints[i];
      final age = _currentTime - fp.birthTime;
      // Smoothly shrink footprint in its final 3.5 seconds before disappearing
      final fade = (1.0 - ((age - (_footprintLifetime - 3.5)) / 3.5).clamp(0.0, 1.0));
      if (fade <= 0.05) continue;

      final scale = 0.85 + 0.15 * fade;
      final n = fp.normal;

      // Slight toe-out splay for left vs right bird foot
      final footYaw = fp.yaw + (fp.isLeft ? 0.10 : -0.10);
      final fwdX = -math.sin(footYaw);
      final fwdZ = -math.cos(footYaw);
      final rightX = math.cos(footYaw);
      final rightZ = -math.sin(footYaw);

      void addGroundedVertex(double wx, double wz) {
        final wy = IslandTerrain.sampleRenderedTriangleHeight(wx, wz) + 0.015;
        positions
          ..add(wx)
          ..add(wy)
          ..add(wz);
        normals
          ..add(n.x)
          ..add(n.y)
          ..add(n.z);
      }

      // Heel anchor point + 3 forward splaying webbed toes
      final heelX = fp.x - fwdX * (0.045 * scale);
      final heelZ = fp.z - fwdZ * (0.045 * scale);

      for (var t = 0; t < 3; t++) {
        final ang = toeAngles[t];
        final len = toeLengths[t] * scale;
        final halfW = 0.024 * scale;

        final cosA = math.cos(ang);
        final sinA = math.sin(ang);
        final dirX = fwdX * cosA + rightX * sinA;
        final dirZ = fwdZ * cosA + rightZ * sinA;
        final perpX = -dirZ;
        final perpZ = dirX;

        final baseIdx = positions.length ~/ 3;
        // Triangle 1 & 2 forming a tapered webbed toe imprint from heel to toe tip
        addGroundedVertex(heelX - perpX * (halfW * 0.65), heelZ - perpZ * (halfW * 0.65));
        addGroundedVertex(heelX + perpX * (halfW * 0.65), heelZ + perpZ * (halfW * 0.65));
        addGroundedVertex(heelX + dirX * (len * 0.72) + perpX * halfW, heelZ + dirZ * (len * 0.72) + perpZ * halfW);
        addGroundedVertex(heelX + dirX * len, heelZ + dirZ * len);
        addGroundedVertex(heelX + dirX * (len * 0.72) - perpX * halfW, heelZ + dirZ * (len * 0.72) - perpZ * halfW);

        indices
          ..add(baseIdx)
          ..add(baseIdx + 1)
          ..add(baseIdx + 2)
          ..add(baseIdx)
          ..add(baseIdx + 2)
          ..add(baseIdx + 3)
          ..add(baseIdx)
          ..add(baseIdx + 3)
          ..add(baseIdx + 4);
      }
    }

    if (positions.isEmpty) {
      return _buildEmptyMeshData();
    }

    return MeshData.build(
      positions: Float32List.fromList(positions),
      normals: Float32List.fromList(normals),
      indices: indices,
    );
  }

  /// Builds the batched 3D mesh of concentric expanding shore water ripples
  /// and small jumping water splash droplets around Dash's feet.
  MeshData _buildWaterEffectsMeshData() {
    if (_ripples.isEmpty && _droplets.isEmpty) {
      return _buildEmptyMeshData();
    }

    final positions = <double>[];
    final normals = <double>[];
    final indices = <int>[];

    void addFlatRing({
      required double cx,
      required double cy,
      required double cz,
      required double radius,
      required double thickness,
    }) {
      const segs = 14;
      final baseIdx = positions.length ~/ 3;
      final rIn = math.max(0.01, radius - thickness * 0.5);
      final rOut = radius + thickness * 0.5;

      for (var i = 0; i <= segs; i++) {
        final a = (i / segs) * math.pi * 2.0;
        final ca = math.cos(a);
        final sa = math.sin(a);
        positions
          ..add(cx + ca * rIn)
          ..add(cy)
          ..add(cz + sa * rIn)
          ..add(cx + ca * rOut)
          ..add(cy)
          ..add(cz + sa * rOut);
        normals
          ..add(0.0)
          ..add(1.0)
          ..add(0.0)
          ..add(0.0)
          ..add(1.0)
          ..add(0.0);
      }

      for (var i = 0; i < segs; i++) {
        final v00 = baseIdx + i * 2;
        final v01 = v00 + 1;
        final v10 = v00 + 2;
        final v11 = v00 + 3;
        indices
          ..add(v00)
          ..add(v01)
          ..add(v11)
          ..add(v00)
          ..add(v11)
          ..add(v10);
      }
    }

    // 1. Concentric expanding shore ripple rings (outer primary crest + inner secondary wavelet)
    for (var i = 0; i < _ripples.length; i++) {
      final r = _ripples[i];
      final progress = ((_currentTime - r.birthTime) / r.duration).clamp(0.0, 1.0);
      final fade = 1.0 - progress;
      final outerRadius = 0.08 + (r.maxRadius - 0.08) * math.pow(progress, 0.72);
      final thickness = (0.036 * fade).clamp(0.004, 0.036);

      addFlatRing(
        cx: r.x,
        cy: r.y,
        cz: r.z,
        radius: outerRadius,
        thickness: thickness,
      );

      if (progress > 0.18) {
        final innerP = ((progress - 0.18) / 0.82).clamp(0.0, 1.0);
        final innerRadius = 0.06 + (r.maxRadius * 0.62 - 0.06) * math.pow(innerP, 0.75);
        addFlatRing(
          cx: r.x,
          cy: r.y,
          cz: r.z,
          radius: innerRadius,
          thickness: thickness * 0.72,
        );
      }
    }

    // 2. Small jumping 3D diamond water splash droplets
    for (var i = 0; i < _droplets.length; i++) {
      final d = _droplets[i];
      final progress = ((_currentTime - d.birthTime) / d.duration).clamp(0.0, 1.0);
      final s = d.size * (1.0 - progress * 0.45);
      final baseIdx = positions.length ~/ 3;

      // Crossed vertical/horizontal droplet octahedron
      final pts = <vm.Vector3>[
        vm.Vector3(d.x, d.y + s * 1.35, d.z),
        vm.Vector3(d.x, d.y - s * 1.15, d.z),
        vm.Vector3(d.x - s, d.y, d.z),
        vm.Vector3(d.x + s, d.y, d.z),
        vm.Vector3(d.x, d.y, d.z - s),
        vm.Vector3(d.x, d.y, d.z + s),
      ];
      final norms = <vm.Vector3>[
        vm.Vector3(0, 1, 0),
        vm.Vector3(0, -1, 0),
        vm.Vector3(-1, 0, 0),
        vm.Vector3(1, 0, 0),
        vm.Vector3(0, 0, -1),
        vm.Vector3(0, 0, 1),
      ];
      for (var k = 0; k < 6; k++) {
        positions
          ..add(pts[k].x)
          ..add(pts[k].y)
          ..add(pts[k].z);
        normals
          ..add(norms[k].x)
          ..add(norms[k].y)
          ..add(norms[k].z);
      }
      indices.addAll(<int>[
        baseIdx + 0, baseIdx + 2, baseIdx + 5,
        baseIdx + 0, baseIdx + 5, baseIdx + 3,
        baseIdx + 0, baseIdx + 3, baseIdx + 4,
        baseIdx + 0, baseIdx + 4, baseIdx + 2,
        baseIdx + 1, baseIdx + 5, baseIdx + 2,
        baseIdx + 1, baseIdx + 3, baseIdx + 5,
      ]);
    }

    if (positions.isEmpty) {
      return _buildEmptyMeshData();
    }

    return MeshData.build(
      positions: Float32List.fromList(positions),
      normals: Float32List.fromList(normals),
      indices: indices,
    );
  }

  /// Generates random 3D 5-armed starfishes and animated crawling beach crabs
  /// across the sandy beaches and sandbars of all 11 Once Islas islands.
  void _populateBeachMarineLife(Scene scene) {
    final marineRng = math.Random(1108);
    _starfishes.clear();
    _crabs.clear();

    bool isSandyBeachSpot(double x, double z) {
      if (IslandTerrain.isOnJetty(x, z)) return false;
      final s = IslandTerrain.sampleTerrain(x, z);
      // Place on wet shoreline & dry golden beach sand (-0.12m to +1.70m), avoiding steep rocks
      return s.height >= -0.12 && s.height <= 1.70 && s.rockiness < 0.58;
    }

    // 1. Hand-placed + randomized cluster around Dash's starting beach on Sallangan
    //    so starfishes and scuttling crabs are immediately visible right at spawn!
    final starterSpots = <({double x, double z, bool isCrab})>[
      (x: -1.8, z: 4.8, isCrab: false),
      (x: 2.3, z: 5.4, isCrab: false),
      (x: -3.4, z: 2.2, isCrab: false),
      (x: 3.8, z: 1.5, isCrab: false),
      (x: -2.2, z: -6.5, isCrab: false),
      (x: 2.8, z: -9.0, isCrab: false),
      (x: -4.5, z: -12.5, isCrab: false),
      (x: 4.2, z: -14.0, isCrab: false),
      (x: -1.5, z: 3.6, isCrab: true),
      (x: 2.0, z: 3.9, isCrab: true),
      (x: -3.2, z: -3.5, isCrab: true),
      (x: 3.1, z: -5.2, isCrab: true),
      (x: -2.6, z: -11.0, isCrab: true),
      (x: 3.4, z: -13.0, isCrab: true),
    ];

    for (var i = 0; i < starterSpots.length; i++) {
      final sp = starterSpots[i];
      if (!isSandyBeachSpot(sp.x, sp.z)) continue;
      if (!sp.isCrab) {
        _starfishes.add(
          _BeachStarfish(
            x: sp.x,
            z: sp.z,
            yaw: marineRng.nextDouble() * math.pi * 2.0,
            radius: 0.24 + marineRng.nextDouble() * 0.12,
            thickness: 0.048 + marineRng.nextDouble() * 0.020,
            armCurl: (marineRng.nextDouble() - 0.5) * 0.28,
            paletteIndex: (i % 3 == 1) ? 1 : 0,
          ),
        );
      } else {
        _crabs.add(
          _BeachCrab(
            homeX: sp.x,
            homeZ: sp.z,
            x: sp.x,
            z: sp.z,
            facingYaw: marineRng.nextDouble() * math.pi * 2.0,
            scale: 0.95 + marineRng.nextDouble() * 0.35,
            crawlSpeed: 0.52 + marineRng.nextDouble() * 0.38,
            roamRadius: 2.8 + marineRng.nextDouble() * 2.2,
            phaseOffset: marineRng.nextDouble() * math.pi * 2.0,
          )
            ..stateTimer = 0.8 + marineRng.nextDouble() * 2.4
            ..lateralDir = marineRng.nextBool() ? 1.0 : -1.0,
        );
      }
    }

    // 2. Scatter starfishes & crawling crabs around the sandy perimeter and landing
    //    sandbars of all 11 Once Islas islands
    for (final isla in IslandTerrain.islas) {
      final starTarget = (isla.id == 1) ? 18 : 11;
      final crabTarget = (isla.id == 1) ? 10 : 6;

      var starsAdded = 0;
      for (var attempt = 0; attempt < 95 && starsAdded < starTarget; attempt++) {
        final angle = marineRng.nextDouble() * math.pi * 2.0;
        final rFrac = 0.52 + marineRng.nextDouble() * 0.78;
        final wx = isla.centerX + math.cos(angle) * isla.radiusX * rFrac;
        final wz = isla.centerZ + math.sin(angle) * isla.radiusZ * rFrac;
        if (!isSandyBeachSpot(wx, wz)) continue;

        _starfishes.add(
          _BeachStarfish(
            x: wx,
            z: wz,
            yaw: marineRng.nextDouble() * math.pi * 2.0,
            radius: 0.22 + marineRng.nextDouble() * 0.15,
            thickness: 0.044 + marineRng.nextDouble() * 0.024,
            armCurl: (marineRng.nextDouble() - 0.5) * 0.32,
            paletteIndex: (marineRng.nextDouble() < 0.34) ? 1 : 0,
          ),
        );
        starsAdded++;
      }

      var crabsAdded = 0;
      for (var attempt = 0; attempt < 80 && crabsAdded < crabTarget; attempt++) {
        final angle = marineRng.nextDouble() * math.pi * 2.0;
        final rFrac = 0.50 + marineRng.nextDouble() * 0.72;
        final wx = isla.centerX + math.cos(angle) * isla.radiusX * rFrac;
        final wz = isla.centerZ + math.sin(angle) * isla.radiusZ * rFrac;
        if (!isSandyBeachSpot(wx, wz)) continue;

        _crabs.add(
          _BeachCrab(
            homeX: wx,
            homeZ: wz,
            x: wx,
            z: wz,
            facingYaw: marineRng.nextDouble() * math.pi * 2.0,
            scale: 0.88 + marineRng.nextDouble() * 0.42,
            crawlSpeed: 0.48 + marineRng.nextDouble() * 0.44,
            roamRadius: 2.5 + marineRng.nextDouble() * 2.8,
            phaseOffset: marineRng.nextDouble() * math.pi * 2.0,
          )
            ..stateTimer = 0.5 + marineRng.nextDouble() * 2.6
            ..isScuttling = marineRng.nextDouble() < 0.75
            ..lateralDir = marineRng.nextBool() ? 1.0 : -1.0,
        );
        crabsAdded++;
      }
    }

    // Build static batched 3D meshes for Coral-Orange Starfishes and Tropical Blue Starfishes
    final coralStarMat = PhysicallyBasedMaterial()
      ..baseColorFactor = vm.Vector4(0.96, 0.33, 0.14, 1.0)
      ..emissiveFactor = vm.Vector4(0.14, 0.04, 0.02, 1.0)
      ..roughnessFactor = 0.62
      ..metallicFactor = 0.0
      ..doubleSided = true;
    _coralStarfishMat = coralStarMat;

    final blueStarMat = PhysicallyBasedMaterial()
      ..baseColorFactor = vm.Vector4(0.14, 0.56, 0.88, 1.0)
      ..emissiveFactor = vm.Vector4(0.04, 0.11, 0.18, 1.0)
      ..roughnessFactor = 0.58
      ..metallicFactor = 0.0
      ..doubleSided = true;
    _blueStarfishMat = blueStarMat;

    final coralStarGeo = MeshGeometry.fromMeshData(
      _buildStarfishesMeshData(paletteIndex: 0),
    );
    final blueStarGeo = MeshGeometry.fromMeshData(
      _buildStarfishesMeshData(paletteIndex: 1),
    );

    final coralStarNode = Node(
      name: 'once_islas_coral_starfishes',
      mesh: Mesh(coralStarGeo, coralStarMat),
    )..shadowStatic = true;
    scene.add(coralStarNode);

    final blueStarNode = Node(
      name: 'once_islas_blue_starfishes',
      mesh: Mesh(blueStarGeo, blueStarMat),
    )..shadowStatic = true;
    scene.add(blueStarNode);

    // Build dynamic updatable batched 3D mesh for Crawling Beach Crabs
    final crabMat = PhysicallyBasedMaterial()
      ..baseColorFactor = vm.Vector4(0.92, 0.26, 0.12, 1.0)
      ..emissiveFactor = vm.Vector4(0.15, 0.05, 0.02, 1.0)
      ..roughnessFactor = 0.46
      ..metallicFactor = 0.0
      ..doubleSided = true;
    _crabMat = crabMat;

    final crabGeo = MeshGeometry.fromMeshData(
      _buildCrawlingCrabsMeshData(),
      storage: GeometryStorage.updatable,
    );
    _crabGeo = crabGeo;

    final crabNode = Node(
      name: 'once_islas_crawling_beach_crabs',
      mesh: Mesh(crabGeo, crabMat),
    )..frustumCulled = false;
    scene.add(crabNode);
  }

  /// Builds a plumpy 3D 5-armed tropical starfish mesh for all starfishes
  /// matching `paletteIndex`, aligned with the beach slope normal under each arm.
  MeshData _buildStarfishesMeshData({required int paletteIndex}) {
    final positions = <double>[];
    final normals = <double>[];
    final indices = <int>[];

    void addTri(vm.Vector3 p0, vm.Vector3 p1, vm.Vector3 p2) {
      final e1 = p1 - p0;
      final e2 = p2 - p0;
      var n = e1.cross(e2);
      if (n.length2 < 1e-10) {
        n = vm.Vector3(0.0, 1.0, 0.0);
      } else {
        n.normalize();
      }
      final base = positions.length ~/ 3;
      for (final p in [p0, p1, p2]) {
        positions
          ..add(p.x)
          ..add(p.y)
          ..add(p.z);
        normals
          ..add(n.x)
          ..add(n.y)
          ..add(n.z);
      }
      indices
        ..add(base)
        ..add(base + 1)
        ..add(base + 2);
    }

    for (var sIdx = 0; sIdx < _starfishes.length; sIdx++) {
      final sf = _starfishes[sIdx];
      if (sf.paletteIndex != paletteIndex) continue;

      vm.Vector3 groundAt(double wx, double wz, double lift) {
        final wy = IslandTerrain.sampleRenderedTriangleHeight(wx, wz) +
            0.008 +
            lift;
        return vm.Vector3(wx, wy, wz);
      }

      final centerApex = groundAt(sf.x, sf.z, sf.thickness);
      final valleys = <vm.Vector3>[];
      final valleyRadius = sf.radius * 0.34;

      for (var arm = 0; arm < 5; arm++) {
        final valleyAngle = sf.yaw + (arm + 0.5) * (2.0 * math.pi / 5.0);
        final vx = sf.x + math.cos(valleyAngle) * valleyRadius;
        final vz = sf.z + math.sin(valleyAngle) * valleyRadius;
        valleys.add(groundAt(vx, vz, sf.thickness * 0.25));
      }

      for (var arm = 0; arm < 5; arm++) {
        final armAngle = sf.yaw + arm * (2.0 * math.pi / 5.0);
        final tipAngle = armAngle + sf.armCurl;

        final midR = sf.radius * 0.62;
        final midX = sf.x + math.cos(armAngle + sf.armCurl * 0.45) * midR;
        final midZ = sf.z + math.sin(armAngle + sf.armCurl * 0.45) * midR;
        final midRidge = groundAt(midX, midZ, sf.thickness * 0.68);

        final perpAngle = armAngle + sf.armCurl * 0.45 + math.pi * 0.5;
        final midHalfW = sf.radius * 0.16;
        final midLeft = groundAt(
          midX - math.cos(perpAngle) * midHalfW,
          midZ - math.sin(perpAngle) * midHalfW,
          0.004,
        );
        final midRight = groundAt(
          midX + math.cos(perpAngle) * midHalfW,
          midZ + math.sin(perpAngle) * midHalfW,
          0.004,
        );

        final tipX = sf.x + math.cos(tipAngle) * sf.radius;
        final tipZ = sf.z + math.sin(tipAngle) * sf.radius;
        final tipPt = groundAt(tipX, tipZ, sf.thickness * 0.15);

        final vLeft = valleys[(arm + 4) % 5];
        final vRight = valleys[arm];

        // Inner dorsal disc to arm mid-ridge
        addTri(centerApex, vLeft, midRidge);
        addTri(centerApex, midRidge, vRight);
        // Inner arm flanks
        addTri(vLeft, midLeft, midRidge);
        addTri(midRidge, midRight, vRight);
        // Outer tapered arm tip facets
        addTri(midRidge, midLeft, tipPt);
        addTri(midRidge, tipPt, midRight);
      }
    }

    if (positions.isEmpty) {
      return _buildEmptyMeshData();
    }

    return MeshData.build(
      positions: Float32List.fromList(positions),
      normals: Float32List.fromList(normals),
      indices: indices,
    );
  }

  /// Updates the autonomous sideways-scuttling behavior of all beach crabs.
  void _updateBeachCrabs(double dt) {
    if (dt <= 0.0) return;
    final clampedDt = math.min(dt, 0.05);

    for (var i = 0; i < _crabs.length; i++) {
      final c = _crabs[i];
      c.stateTimer -= clampedDt;
      if (c.stateTimer <= 0.0) {
        if (c.isScuttling) {
          // Pause briefly on the sand and wiggle claws
          c.isScuttling = false;
          c.stateTimer = 0.55 + _rng.nextDouble() * 1.45;
        } else {
          // Resume scuttling sideways across the beach
          c.isScuttling = true;
          c.stateTimer = 1.1 + _rng.nextDouble() * 2.4;
          if (_rng.nextDouble() < 0.45) {
            c.lateralDir = -c.lateralDir;
          }
          c.facingYaw += (_rng.nextDouble() - 0.5) * 0.55;
        }
      }

      if (!c.isScuttling) continue;

      // Crabs scuttle sideways along their local right/left axis (`facingYaw`)
      final sideX = math.cos(c.facingYaw) * c.lateralDir;
      final sideZ = -math.sin(c.facingYaw) * c.lateralDir;

      final stepDist = c.crawlSpeed * clampedDt;
      final nextX = c.x + sideX * stepDist;
      final nextZ = c.z + sideZ * stepDist;

      final dxHome = nextX - c.homeX;
      final dzHome = nextZ - c.homeZ;
      final distHome2 = dxHome * dxHome + dzHome * dzHome;

      final sample = IslandTerrain.sampleTerrain(nextX, nextZ);
      final validSand = sample.height >= -0.10 &&
          sample.height <= 1.85 &&
          sample.rockiness < 0.65 &&
          !IslandTerrain.isOnJetty(nextX, nextZ);

      if (validSand && distHome2 <= c.roamRadius * c.roamRadius) {
        c.x = nextX;
        c.z = nextZ;
        c.legPhase += stepDist * 26.0;
      } else {
        // Reverse lateral scuttling direction to stay within its sandy beach zone
        c.lateralDir = -c.lateralDir;
        c.facingYaw += (_rng.nextDouble() - 0.5) * 0.40;
      }
    }
  }

  /// Builds the batched 3D mesh for all crawling beach crabs (domed oval
  /// carapace, 2 raised front pincer claws that bob and snap, and 6 jointed
  /// scuttling legs with alternating gait).
  MeshData _buildCrawlingCrabsMeshData() {
    if (_crabs.isEmpty) {
      return _buildEmptyMeshData();
    }

    final positions = <double>[];
    final normals = <double>[];
    final indices = <int>[];

    void addTri(vm.Vector3 p0, vm.Vector3 p1, vm.Vector3 p2) {
      final e1 = p1 - p0;
      final e2 = p2 - p0;
      var n = e1.cross(e2);
      if (n.length2 < 1e-10) {
        n = vm.Vector3(0.0, 1.0, 0.0);
      } else {
        n.normalize();
      }
      final base = positions.length ~/ 3;
      for (final p in [p0, p1, p2]) {
        positions
          ..add(p.x)
          ..add(p.y)
          ..add(p.z);
        normals
          ..add(n.x)
          ..add(n.y)
          ..add(n.z);
      }
      indices
        ..add(base)
        ..add(base + 1)
        ..add(base + 2);
    }

    for (var i = 0; i < _crabs.length; i++) {
      final c = _crabs[i];
      final s = c.scale;
      final groundY = IslandTerrain.sampleRenderedTriangleHeight(c.x, c.z) + 0.010;
      final nGround = IslandTerrain.sampleRenderedTriangleNormal(c.x, c.z);

      // Local coordinate frame on the sloped beach surface
      final fwd = vm.Vector3(-math.sin(c.facingYaw), 0.0, -math.cos(c.facingYaw));
      final right = vm.Vector3(math.cos(c.facingYaw), 0.0, -math.sin(c.facingYaw));
      final up = (vm.Vector3(0.0, 1.0, 0.0) * 0.35 + nGround * 0.65).normalized();

      // Slight body bob while scuttling
      final bodyBob = c.isScuttling
          ? (math.sin(c.legPhase * 2.0).abs() * 0.008 * s)
          : 0.0;
      final origin = vm.Vector3(c.x, groundY + bodyBob, c.z);

      vm.Vector3 localPt(double lx, double ly, double lz) {
        return origin + right * (lx * s) + up * (ly * s) + fwd * (lz * s);
      }

      // 1. 6-sided Domed Crab Carapace (wider across X than deep along Z)
      const rx = 0.145;
      const rz = 0.105;
      const bellyH = 0.030;
      const rimH = 0.056;
      const domeH = 0.095;

      final domeTop = localPt(0.0, domeH, 0.0);
      final bellyBot = localPt(0.0, bellyH, 0.0);
      final rimPts = <vm.Vector3>[
        localPt(0.0, rimH, rz), // 0: Front rostrum
        localPt(rx, rimH, rz * 0.42), // 1: Front-right anterolateral spine
        localPt(rx * 0.86, rimH, -rz * 0.58), // 2: Rear-right flank
        localPt(0.0, rimH, -rz), // 3: Rear carapace edge
        localPt(-rx * 0.86, rimH, -rz * 0.58), // 4: Rear-left flank
        localPt(-rx, rimH, rz * 0.42), // 5: Front-left anterolateral spine
      ];

      for (var k = 0; k < 6; k++) {
        final nextK = (k + 1) % 6;
        addTri(domeTop, rimPts[nextK], rimPts[k]);
        addTri(bellyBot, rimPts[k], rimPts[nextK]);
      }

      // 2. Pair of Raised Front Pincer Claws (Chelipeds) with animated defensive wave
      for (final side in <double>[-1.0, 1.0]) {
        final clawWave = math.sin(
              _currentTime * 3.8 + c.phaseOffset + (side > 0 ? 0.0 : 1.7),
            ) *
            0.022;
        final sh0 = localPt(side * 0.095, 0.052, 0.068);
        final sh1 = localPt(side * 0.072, 0.064, 0.088);
        final elbow = localPt(side * 0.185, 0.074 + clawWave * 0.5, 0.145);
        final pincerUpper =
            localPt(side * 0.135, 0.105 + clawWave, 0.228);
        final pincerLower =
            localPt(side * 0.115, 0.062 + clawWave * 0.7, 0.215);

        if (side > 0) {
          addTri(sh0, elbow, sh1);
          addTri(sh1, elbow, pincerUpper);
          addTri(elbow, pincerLower, pincerUpper);
        } else {
          addTri(sh0, sh1, elbow);
          addTri(sh1, pincerUpper, elbow);
          addTri(elbow, pincerUpper, pincerLower);
        }
      }

      // 3. 6 Jointed Walking Legs (3 per side) with alternating tripod scuttling gait
      const legZOffsets = <double>[0.042, -0.008, -0.058];
      for (var l = 0; l < 3; l++) {
        final lz = legZOffsets[l];
        for (var sIdx = 0; sIdx < 2; sIdx++) {
          final side = (sIdx == 0) ? -1.0 : 1.0;
          // Alternating tripod phase: (L0, R1, L2) vs (R0, L1, R2)
          final tripodOffset = ((l + sIdx) % 2 == 0) ? 0.0 : math.pi;
          final phase = c.legPhase + tripodOffset + c.phaseOffset;
          final stride = c.isScuttling ? math.sin(phase) : 0.0;
          final lift = c.isScuttling ? math.max(0.0, math.cos(phase)) : 0.0;

          final hipA = localPt(side * 0.115, 0.046, lz + 0.016);
          final hipB = localPt(side * 0.115, 0.046, lz - 0.016);
          final knee = localPt(
            side * (0.205 + stride * 0.028 * c.lateralDir * side),
            0.082 + lift * 0.032,
            lz + stride * 0.015,
          );
          final footTip = localPt(
            side * (0.265 + stride * 0.048 * c.lateralDir * side),
            0.002 + lift * 0.038,
            lz + stride * 0.022,
          );

          if (side > 0) {
            addTri(hipA, knee, hipB);
            addTri(hipA, footTip, knee);
            addTri(knee, footTip, hipB);
          } else {
            addTri(hipA, hipB, knee);
            addTri(hipA, knee, footTip);
            addTri(knee, hipB, footTip);
          }
        }
      }
    }

    return MeshData.build(
      positions: Float32List.fromList(positions),
      normals: Float32List.fromList(normals),
      indices: indices,
    );
  }

  static MeshData _buildEmptyMeshData() {
    return MeshData.build(
      positions: Float32List.fromList(const <double>[0, -50, 0, 0, -50, 0, 0, -50, 0]),
      normals: Float32List.fromList(const <double>[0, 1, 0, 0, 1, 0, 0, 1, 0]),
      indices: const <int>[0, 1, 2],
    );
  }
}
