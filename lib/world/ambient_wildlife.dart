import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../ocean/wave_field.dart';
import 'island_terrain.dart';

/// Patrol route and state for an autonomous NPC vinta sailing across Once Islas.
class AmbientVinta {
  AmbientVinta({
    required this.node,
    required this.centerX,
    required this.centerZ,
    required this.radiusX,
    required this.radiusZ,
    required this.angularSpeed,
    required this.phaseOffset,
    required this.scale,
    this.figureEight = false,
  });

  final Node node;
  final double centerX;
  final double centerZ;
  final double radiusX;
  final double radiusZ;
  final double angularSpeed;
  final double phaseOffset;
  final double scale;
  final bool figureEight;

  vm.Vector3 position = vm.Vector3.zero();
  double heading = 0.0;

  /// `true` while the vessel rests at anchor instead of following its route.
  bool isMoored = false;
  double _mooredX = 0.0;
  double _mooredZ = 0.0;
  double _mooredHeading = 0.0;

  /// `true` while the player's `VintaController` is driving this vessel.
  bool controlled = false;

  /// Temporary sideways offset from vessel-vessel collision avoidance (decays).
  final vm.Vector2 avoidOffset = vm.Vector2.zero();

  /// A stationary vessel anchored at `(x, z)` facing [heading].
  factory AmbientVinta.moored({
    required Node node,
    required double x,
    required double z,
    required double heading,
    required double scale,
  }) {
    final v = AmbientVinta(
      node: node,
      centerX: x,
      centerZ: z,
      radiusX: 0.0,
      radiusZ: 0.0,
      angularSpeed: 0.0,
      phaseOffset: 0.0,
      scale: scale,
    );
    v.mooredAt(x, z, heading);
    return v;
  }

  /// Hull collision radius in metres.
  double get collisionRadius => 4.8 * scale / 1.85;

  /// Anchors the vessel at `(x, z)` facing [facing].
  void mooredAt(double x, double z, double facing) {
    isMoored = true;
    controlled = false;
    _mooredX = x;
    _mooredZ = z;
    _mooredHeading = facing;
    avoidOffset.setZero();
  }

  /// Anchors the vessel exactly where it currently floats.
  void moorHere() => mooredAt(position.x, position.z, heading);

  double _heave = 0.0;
  double _pitch = 0.0;
  double _roll = 0.0;

  void update(double dt, double elapsedSeconds) {
    if (controlled) return;

    final t = elapsedSeconds * angularSpeed + phaseOffset;
    double x, z, vx, vz;
    if (isMoored) {
      x = _mooredX;
      z = _mooredZ;
      vx = math.sin(_mooredHeading);
      vz = math.cos(_mooredHeading);
    } else if (figureEight) {
      x = centerX + math.sin(t) * radiusX;
      z = centerZ + math.sin(t * 2.0) * radiusZ * 0.55;
      vx = math.cos(t) * radiusX * angularSpeed;
      vz = math.cos(t * 2.0) * 2.0 * radiusZ * 0.55 * angularSpeed;
    } else {
      x = centerX + math.cos(t) * radiusX;
      z = centerZ + math.sin(t) * radiusZ;
      vx = -math.sin(t) * radiusX * angularSpeed;
      vz = math.cos(t) * radiusZ * angularSpeed;
    }

    // Apply (and slowly relax) the collision-avoidance offset while sailing
    if (!isMoored) {
      x += avoidOffset.x;
      z += avoidOffset.y;
      if (dt > 0.0) avoidOffset.scale(math.exp(-dt * 0.6));
    }

    // Keep ambient vinta in navigable water (> 0.65m water depth)
    final sandH = IslandTerrain.sampleSandHeight(x, z);
    if (!isMoored && sandH > -0.65) {
      final nearest = IslandTerrain.findNearestIsla(x, z);
      final dx = x - nearest.centerX;
      final dz = z - nearest.centerZ;
      final d = math.max(1.0, math.sqrt(dx * dx + dz * dz));
      final pushR = nearest.maxRadius * 1.48;
      if (d < pushR) {
        x = nearest.centerX + (dx / d) * pushR;
        z = nearest.centerZ + (dz / d) * pushR;
      }
    }

    // vinta.glb has its bow along local +Z
    heading = isMoored ? _mooredHeading : math.atan2(vx, vz);
    final sinH = math.sin(heading);
    final cosH = math.cos(heading);

    final bowX = x + 2.5 * sinH;
    final bowZ = z + 2.5 * cosH;
    final sternX = x - 2.5 * sinH;
    final sternZ = z - 2.5 * cosH;
    final portX = x + 2.0 * cosH;
    final portZ = z - 2.0 * sinH;
    final stbdX = x - 2.0 * cosH;
    final stbdZ = z + 2.0 * sinH;

    final hBow = WaveField.sampleAt(bowX, bowZ, elapsedSeconds).height;
    final hStern = WaveField.sampleAt(sternX, sternZ, elapsedSeconds).height;
    final hPort = WaveField.sampleAt(portX, portZ, elapsedSeconds).height;
    final hStbd = WaveField.sampleAt(stbdX, stbdZ, elapsedSeconds).height;

    final targetHeave = (hBow + hStern + hPort + hStbd) * 0.25 + 0.08;
    final targetPitch = math.atan2(hBow - hStern, 5.0);
    final targetRoll = math.atan2(hStbd - hPort, 4.0);

    final smooth = dt > 0.0 ? math.min(1.0, dt * 8.0) : 1.0;
    _heave += (targetHeave - _heave) * smooth;
    _pitch += (targetPitch - _pitch) * smooth;
    _roll += (targetRoll - _roll) * smooth;

    position = vm.Vector3(x, _heave, z);
    node.position = position;
    node.scale = vm.Vector3.all(scale);

    final qYaw = vm.Quaternion.axisAngle(vm.Vector3(0.0, 1.0, 0.0), heading);
    final qPitch = vm.Quaternion.axisAngle(vm.Vector3(1.0, 0.0, 0.0), -_pitch);
    final qRoll = vm.Quaternion.axisAngle(vm.Vector3(0.0, 0.0, 1.0), _roll);
    node.rotation = qYaw * qPitch * qRoll;
  }
}

/// Animated 3D tropical sea bird (coastal gull or Zamboanga Brahminy kite)
/// with articulated flapping left/right wing nodes and banking flight paths.
class AmbientSeaBird {
  AmbientSeaBird({
    required this.rootNode,
    required this.leftWingNode,
    required this.rightWingNode,
    required this.centerX,
    required this.centerZ,
    required this.baseAltitude,
    required this.radiusX,
    required this.radiusZ,
    required this.angularSpeed,
    required this.phaseOffset,
    required this.flapFrequency,
    required this.scale,
    this.figureEight = false,
  });

  final Node rootNode;
  final Node leftWingNode;
  final Node rightWingNode;
  final double centerX;
  final double centerZ;
  final double baseAltitude;
  final double radiusX;
  final double radiusZ;
  final double angularSpeed;
  final double phaseOffset;
  final double flapFrequency;
  final double scale;
  final bool figureEight;

  void update(double elapsedSeconds) {
    final t = elapsedSeconds * angularSpeed + phaseOffset;

    double x, z, vx, vz, turnCurvature;
    if (figureEight) {
      x = centerX + math.sin(t) * radiusX;
      z = centerZ + math.sin(t * 2.0) * radiusZ * 0.55;
      vx = math.cos(t) * radiusX * angularSpeed;
      vz = math.cos(t * 2.0) * 2.0 * radiusZ * 0.55 * angularSpeed;
      turnCurvature = -math.sin(t * 2.0) * 0.42;
    } else {
      x = centerX + math.cos(t) * radiusX;
      z = centerZ + math.sin(t) * radiusZ;
      vx = -math.sin(t) * radiusX * angularSpeed;
      vz = math.cos(t) * radiusZ * angularSpeed;
      turnCurvature = (angularSpeed >= 0 ? -0.32 : 0.32);
    }

    // Gentle thermal altitude wave
    final y = baseAltitude +
        math.sin(t * 1.6 + phaseOffset) * 2.4 +
        math.cos(t * 0.7) * 1.4;
    final vy = math.cos(t * 1.6 + phaseOffset) * 1.6 * angularSpeed * 2.4;

    final horizSpeed = math.max(0.01, math.sqrt(vx * vx + vz * vz));
    final yaw = math.atan2(vx, vz);
    final pitch = math.atan2(vy, horizSpeed).clamp(-0.38, 0.38);
    final bankRoll = turnCurvature;

    // Alternating active flapping burst and outstretched thermal gliding
    final glideCycle = math.sin(elapsedSeconds * 0.85 + phaseOffset * 2.3);
    final isGliding = glideCycle > 0.38 && vy <= 0.25;
    final flapAmp = isGliding ? 0.08 : 0.58;
    final flapPhase = elapsedSeconds * flapFrequency + phaseOffset * 5.0;
    final wingAngle = isGliding
        ? 0.10 + math.sin(flapPhase * 0.35) * flapAmp
        : math.sin(flapPhase) * flapAmp;

    // Slight body vertical bob locked in anti-phase with wing downstroke
    final bodyBob = isGliding ? 0.0 : -math.sin(flapPhase) * 0.07;

    rootNode
      ..position = vm.Vector3(x, y + bodyBob, z)
      ..scale = vm.Vector3.all(scale);

    final qYaw = vm.Quaternion.axisAngle(vm.Vector3(0.0, 1.0, 0.0), yaw);
    final qPitch = vm.Quaternion.axisAngle(vm.Vector3(1.0, 0.0, 0.0), -pitch);
    final qRoll = vm.Quaternion.axisAngle(vm.Vector3(0.0, 0.0, 1.0), bankRoll);
    rootNode.rotation = qYaw * qPitch * qRoll;

    // Flap left wing (+X side) around Z axis, right wing (-X side) inversely
    leftWingNode.rotation = vm.Quaternion.axisAngle(
      vm.Vector3(0.0, 0.0, 1.0),
      wingAngle,
    );
    rightWingNode.rotation = vm.Quaternion.axisAngle(
      vm.Vector3(0.0, 0.0, 1.0),
      -wingAngle,
    );
  }
}

/// Manages the ambient fleet of sailing vintas and flocks of flying sea birds
/// across the 11-island Once Islas open-world archipelago.
class AmbientArchipelagoLife {
  final List<AmbientVinta> vintas = <AmbientVinta>[];

  /// The vessel the player started with (also a regular boardable vessel).
  AmbientVinta? playerBoat;

  /// Every boat in the archipelago: the 10 fleet vintas plus the player's own.
  List<AmbientVinta> get allVessels => <AmbientVinta>[
    ...vintas,
    if (playerBoat != null) playerBoat!,
  ];
  final List<AmbientSeaBird> birds = <AmbientSeaBird>[];

  MeshGeometry? _sailGeo;
  MeshGeometry? _pennantGeo;
  MeshGeometry? _palmFrondsGeo;

  /// World `(x, z)` coordinates of all autonomous sailing vintas (for the radar map).
  List<vm.Vector2> get vintaPositions => <vm.Vector2>[
    for (final v in allVessels) vm.Vector2(v.position.x, v.position.z),
  ];

  /// Equips `palmTemplate` with an updatable wind-swaying coconut palm fronds
  /// geometry so all 75+ cloned palm trees across the 11 islands gently sway
  /// and rustle their leaves in the tropical wind.
  void equipAnimatedPalmFronds(Node palmTemplate) {
    final frondsGeo = MeshGeometry.fromMeshData(
      _buildWavingPalmFrondsMeshData(time: 0.0),
      storage: GeometryStorage.updatable,
    );
    _palmFrondsGeo = frondsGeo;

    final frondsChild = palmTemplate.getChildByName('palm_fronds');
    if (frondsChild != null) {
      final existingPrims = frondsChild.mesh?.primitives;
      final existingMat =
          (existingPrims != null && existingPrims.isNotEmpty)
              ? existingPrims.first.material
              : (PhysicallyBasedMaterial()
                ..baseColorFactor = vm.Vector4(0.20, 0.68, 0.16, 1.0)
                ..roughnessFactor = 0.65
                ..doubleSided = true);
      frondsChild.mesh = Mesh(frondsGeo, existingMat);
    }
  }

  /// Spawns 10 autonomous sailing vintas (each with a unique Zamboanga geometric
  /// sail pattern & masthead/yard pennant flags) and 9 flying sea birds into `scene`,
  /// and also equips the player's `vintaTemplate` with waving pennant flags & royal tapestry sail.
  void populate({
    required Scene scene,
    required Node vintaTemplate,
  }) {
    final sailGeo = MeshGeometry.fromMeshData(
      _buildVintaLugSailMeshData(time: 0.0),
      storage: GeometryStorage.updatable,
    );
    final pennantGeo = MeshGeometry.fromMeshData(
      _buildVintaPennantFlagsMeshData(time: 0.0),
      storage: GeometryStorage.updatable,
    );
    _sailGeo = sailGeo;
    _pennantGeo = pennantGeo;

    // Equip the player's vinta (pattern 0) with its royal tapestry sail & 3D pennant flags
    _applyCustomSailAndFlags(
      vintaNode: vintaTemplate,
      patternIndex: 0,
      sailGeo: sailGeo,
      pennantGeo: pennantGeo,
    );

    _spawnSailingVintaFleet(
      scene,
      vintaTemplate,
      sailGeo: sailGeo,
      pennantGeo: pennantGeo,
    );
    _spawnFlyingBirdFlocks(scene);
  }

  void update(double dt, double elapsedSeconds) {
    // Animate the waving lug sail cloth, fluttering swallowtail pennant flags,
    // and wind-swaying coconut palm leaves
    _sailGeo?.applyMeshData(_buildVintaLugSailMeshData(time: elapsedSeconds));
    _pennantGeo?.applyMeshData(
      _buildVintaPennantFlagsMeshData(time: elapsedSeconds),
    );
    _palmFrondsGeo?.applyMeshData(
      _buildWavingPalmFrondsMeshData(time: elapsedSeconds),
    );

    for (var i = 0; i < vintas.length; i++) {
      vintas[i].update(dt, elapsedSeconds);
    }
    playerBoat?.update(dt, elapsedSeconds);
    for (var i = 0; i < birds.length; i++) {
      birds[i].update(elapsedSeconds);
    }
  }

  void _spawnSailingVintaFleet(
    Scene scene,
    Node vintaTemplate, {
    required MeshGeometry sailGeo,
    required MeshGeometry pennantGeo,
  }) {
    final routes = <({
      double cx,
      double cz,
      double rx,
      double rz,
      double speed,
      double phase,
      double scale,
      bool fig8,
    })>[
      // 1. Main channel patrol between Sallangan (Island 1) and Baguias (Island 7)
      (
        cx: -55.0,
        cz: -72.0,
        rx: 56.0,
        rz: 26.0,
        speed: 0.095,
        phase: 0.4,
        scale: 1.80,
        fig8: false,
      ),
      // 2. Eastern passage between Sallangan, Simaddang, and Baguias
      (
        cx: 78.0,
        cz: -64.0,
        rx: 48.0,
        rz: 52.0,
        speed: -0.085,
        phase: 1.9,
        scale: 1.92,
        fig8: true,
      ),
      // 3. Buh-Buh & Baung-Baung emerald channel cruiser
      (
        cx: 265.0,
        cz: -165.0,
        rx: 58.0,
        rz: 42.0,
        speed: 0.092,
        phase: 3.1,
        scale: 1.75,
        fig8: false,
      ),
      // 4. Bisaya-Bisaya sea stacks & cliff cove tour vinta
      (
        cx: 385.0,
        cz: 42.0,
        rx: 64.0,
        rz: 44.0,
        speed: -0.078,
        phase: 0.8,
        scale: 1.98,
        fig8: false,
      ),
      // 5. Lambang-Lambang & Kabugan western strait vinta
      (
        cx: -235.0,
        cz: -215.0,
        rx: 56.0,
        rz: 65.0,
        speed: 0.082,
        phase: 2.4,
        scale: 1.85,
        fig8: true,
      ),
      // 6. Central Once Islas triangle (Baguias - Kabugan - Sirommon)
      (
        cx: -48.0,
        cz: -295.0,
        rx: 54.0,
        rz: 56.0,
        speed: -0.088,
        phase: 4.2,
        scale: 1.78,
        fig8: false,
      ),
      // 7. Panganak coral reef & Buh-Buh outer channel
      (
        cx: 125.0,
        cz: -215.0,
        rx: 55.0,
        rz: 46.0,
        speed: 0.096,
        phase: 5.1,
        scale: 1.72,
        fig8: false,
      ),
      // 8. Sirommon famous crescent white sandbar lagoon vinta
      (
        cx: 105.0,
        cz: -465.0,
        rx: 62.0,
        rz: 38.0,
        speed: -0.092,
        phase: 1.3,
        scale: 1.90,
        fig8: false,
      ),
      // 9. Northern passage between Sirommon and Lampinigin
      (
        cx: -135.0,
        cz: -455.0,
        rx: 68.0,
        rz: 42.0,
        speed: 0.076,
        phase: 3.7,
        scale: 1.82,
        fig8: true,
      ),
      // 10. Lampinigin outer Moro Gulf patrol vinta
      (
        cx: -355.0,
        cz: -385.0,
        rx: 54.0,
        rz: 58.0,
        speed: -0.086,
        phase: 2.0,
        scale: 1.88,
        fig8: false,
      ),
    ];

    for (var i = 0; i < routes.length; i++) {
      final r = routes[i];
      final node = vintaTemplate.clone()..name = 'ambient_vinta_$i';
      _applyCustomSailAndFlags(
        vintaNode: node,
        patternIndex: i + 1,
        sailGeo: sailGeo,
        pennantGeo: pennantGeo,
      );
      scene.add(node);
      final ambientVinta = AmbientVinta(
        node: node,
        centerX: r.cx,
        centerZ: r.cz,
        radiusX: r.rx,
        radiusZ: r.rz,
        angularSpeed: r.speed,
        phaseOffset: r.phase,
        scale: r.scale,
        figureEight: r.fig8,
      );
      ambientVinta.update(0.0, 0.0);
      vintas.add(ambientVinta);
    }
  }

  /// Replaces a vinta's sail mesh with a unique Zamboanga geometric tapestry
  /// material (`patternIndex` in `0..10`) and attaches 3D fluttering pennant flags
  /// at the masthead, upper yard peak, aft boom, bow finial, and stern finial.
  static void _applyCustomSailAndFlags({
    required Node vintaNode,
    required int patternIndex,
    required MeshGeometry sailGeo,
    required MeshGeometry pennantGeo,
  }) {
    final sailTex = _buildVintaSailTexture(patternIndex);
    final sailMat = PhysicallyBasedMaterial(
      baseColorTexture: sailTex,
      emissiveTexture: sailTex,
    )
      ..baseColorFactor = vm.Vector4(1.0, 1.0, 1.0, 1.0)
      ..emissiveFactor = vm.Vector4(0.58, 0.58, 0.58, 1.0)
      ..roughnessFactor = 0.88
      ..metallicFactor = 0.0
      ..doubleSided = true;

    final sailChild = vintaNode.getChildByName('vinta_sail');
    if (sailChild != null) {
      sailChild.mesh = Mesh(sailGeo, sailMat);
    }

    final existingFlags = vintaNode.getChildByName('vinta_pennant_flags');
    if (existingFlags != null) {
      existingFlags.mesh = Mesh(pennantGeo, sailMat);
    } else {
      vintaNode.add(
        Node(
          name: 'vinta_pennant_flags',
          mesh: Mesh(pennantGeo, sailMat),
        ),
      );
    }
  }

  /// Procedurally generates 11 distinct Zamboanga *Regatta de Zamboanga* Moro
  /// geometric sail textures (`128x128` RGBA8888):
  /// - 0: Royal Pis Syabit Diamond & Cross Tapestry
  /// - 1: Sulu Sunburst Radial Rays
  /// - 2: Badjao Nested Chevron Waves
  /// - 3: Yakan Seputangan Argyle Diamond Lattice
  /// - 4: Zamboanga Regatta Diagonal Stripes & Sawtooth Border
  /// - 5: Moro Concentric Temple Frames & Corner Triangles
  /// - 6: Tausug Kris Zig-Zag Lightning Bands
  /// - 7: Celebes Patchwork Checkers & Stripes
  /// - 8: Mindanao Eight-Pointed Star Mandala
  /// - 9: Samal Lagoon Festival Pennant Triangles
  /// - 10: Basilan Strait Harlequin Diamonds
  static Texture2D _buildVintaSailTexture(int patternIndex) {
    const size = 128;
    final pixels = Uint8List(size * size * 4);

    // 11 vibrant 5-color Zamboanga Moro woven palettes (RGB triples)
    const palettes = <List<List<int>>>[
      // 0: Royal Crimson, Saffron Gold, Emerald, Deep Indigo, Ivory
      [
        [214, 28, 48],
        [252, 196, 25],
        [18, 168, 106],
        [28, 36, 112],
        [250, 244, 228],
      ],
      // 1: Fiery Tangerine, Sunburst Gold, Hot Magenta, Cobalt Blue, White
      [
        [248, 94, 22],
        [255, 212, 38],
        [218, 28, 124],
        [22, 78, 198],
        [252, 248, 240],
      ],
      // 2: Turquoise Lagoon, Coral Red, Sunny Yellow, Deep Navy, Cream
      [
        [18, 188, 196],
        [238, 62, 56],
        [252, 218, 44],
        [18, 38, 92],
        [248, 246, 232],
      ],
      // 3: Royal Purple, Ruby Red, Lime Emerald, Amber Gold, Ivory
      [
        [124, 32, 168],
        [212, 24, 68],
        [64, 196, 72],
        [250, 176, 24],
        [250, 245, 235],
      ],
      // 4: Electric Magenta, Cyan-Aqua, Gold, Deep Violet, White
      [
        [224, 24, 132],
        [24, 206, 224],
        [255, 198, 28],
        [68, 22, 118],
        [252, 252, 252],
      ],
      // 5: Scarlet Red, Goldenrod, Jade Green, Midnight Blue, White
      [
        [228, 36, 36],
        [246, 188, 24],
        [22, 158, 118],
        [20, 32, 84],
        [250, 248, 242],
      ],
      // 6: Cobalt Blue, Tangerine Orange, Bright Yellow, Crimson, Cream
      [
        [24, 88, 214],
        [248, 112, 20],
        [254, 224, 42],
        [198, 22, 54],
        [248, 244, 226],
      ],
      // 7: Emerald Green, Saffron Gold, Magenta-Rose, Indigo, Ivory
      [
        [20, 164, 88],
        [252, 184, 24],
        [214, 36, 112],
        [36, 28, 98],
        [250, 246, 236],
      ],
      // 8: Amber Gold, Ruby Crimson, Turquoise, Dark Plum, White
      [
        [248, 168, 20],
        [204, 24, 58],
        [26, 192, 184],
        [62, 18, 78],
        [252, 248, 240],
      ],
      // 9: Coral Pink, Aqua Cyan, Golden Yellow, Ultramarine, White
      [
        [244, 72, 98],
        [28, 202, 198],
        [252, 208, 36],
        [26, 48, 156],
        [252, 250, 246],
      ],
      // 10: Saffron Gold, Crimson Red, Teal, Deep Purple, Ivory
      [
        [250, 192, 28],
        [218, 32, 48],
        [18, 152, 158],
        [78, 24, 114],
        [250, 246, 232],
      ],
    ];

    final pal = palettes[patternIndex % palettes.length];
    final pType = patternIndex % 11;

    var out = 0;
    for (var y = 0; y < size; y++) {
      final v = y / (size - 1);
      final cy = v - 0.5;
      for (var x = 0; x < size; x++) {
        final u = x / (size - 1);
        final cx = u - 0.5;

        // Outer decorative woven border frame on all sails
        final edgeDist = math.min(
          math.min(u, 1.0 - u),
          math.min(v, 1.0 - v),
        );
        int colorIdx;

        if (edgeDist < 0.045) {
          colorIdx = 3;
        } else if (edgeDist < 0.085) {
          // Sawtooth triangular border trim
          final saw = ((u * 16.0).floor() + (v * 16.0).floor()) & 1;
          colorIdx = saw == 0 ? 1 : 4;
        } else {
          switch (pType) {
            case 0:
              // Pis Syabit concentric diamond & stepped cross tapestry
              final manhattan = (cx.abs() + cy.abs()) * 14.0;
              final cross = (cx.abs() < 0.07 || cy.abs() < 0.07);
              colorIdx = cross ? 4 : (manhattan.floor() % 4);
            case 1:
              // Sulu Sunburst radial rays from bottom-left tack corner
              final ang = math.atan2(v, u);
              final r = math.sqrt(u * u + v * v);
              final ray = (ang / (math.pi * 0.5) * 9.0).floor();
              colorIdx = r < 0.24 ? 1 : ((ray + (r * 5.0).floor()) % 4);
            case 2:
              // Badjao nested V-shaped chevron waves
              final chev = ((v * 8.0 + (cx.abs() * 6.0)).floor());
              colorIdx = chev % 4;
            case 3:
              // Yakan Seputangan argyle diamond lattice
              final d1 = ((u + v) * 8.0).floor();
              final d2 = ((u - v + 2.0) * 8.0).floor();
              final isGridLine =
                  (((u + v) * 8.0) % 1.0 < 0.14) ||
                  (((u - v + 2.0) * 8.0) % 1.0 < 0.14);
              colorIdx = isGridLine ? 4 : ((d1 + d2).abs() % 4);
            case 4:
              // Zamboanga Regatta diagonal bands with sawtooth teeth
              final tooth = ((u - v) * 18.0).floor() & 1;
              final band = ((u + v) * 7.0 + tooth * 0.22).floor();
              colorIdx = band % 5;
            case 5:
              // Moro concentric temple frames & corner triangles
              final boxD = (math.max(cx.abs(), cy.abs()) * 14.0).floor();
              final diag = (cx.abs() - cy.abs()).abs() < 0.06;
              colorIdx = diag ? 4 : (boxD % 4);
            case 6:
              // Tausug Kris zig-zag lightning bands
              final zig = (((u * 10.0) % 1.0) - 0.5).abs() * 2.0;
              final band = (v * 8.0 + zig * 0.85).floor();
              colorIdx = band % 4;
            case 7:
              // Celebes patchwork checkers & stripes
              final bx = (u * 6.0).floor();
              final by = (v * 6.0).floor();
              colorIdx = ((bx + by) % 2 == 0)
                  ? ((bx * 2 + by) % 4)
                  : (((u * 24.0).floor() & 1) == 0 ? 4 : 1);
            case 8:
              // Mindanao eight-pointed star mandala
              final r = math.sqrt(cx * cx + cy * cy);
              final ang = math.atan2(cy, cx);
              final star =
                  0.22 + 0.10 * math.cos(ang * 8.0);
              colorIdx = r < star
                  ? ((r * 18.0).floor() % 2 == 0 ? 1 : 4)
                  : (((r * 12.0).floor() + (ang * 4.0 / math.pi).floor()).abs() %
                        4);
            case 9:
              // Samal Lagoon festival pennant triangles
              final row = (v * 7.0).floor();
              final localV = (v * 7.0) % 1.0;
              final triWave = (((u * 9.0 + row * 0.5) % 1.0) - 0.5).abs() * 2.0;
              colorIdx = localV < triWave ? (row % 4) : ((row + 2) % 5);
            default:
              // Basilan Strait harlequin diamonds & stripes
              final hu = (u + v) * 7.0;
              final hv = (u - v + 1.0) * 7.0;
              colorIdx = ((hu.floor() + hv.floor()) & 1) == 0
                  ? (hu.floor() % 4)
                  : 4;
          }
        }

        final rgb = pal[colorIdx % pal.length];
        // Subtle woven fabric thread texture
        final weave = (((x ^ y) & 1) == 0) ? 1.03 : 0.97;
        pixels[out++] = (rgb[0] * weave).round().clamp(0, 255);
        pixels[out++] = (rgb[1] * weave).round().clamp(0, 255);
        pixels[out++] = (rgb[2] * weave).round().clamp(0, 255);
        pixels[out++] = 255;
      }
    }

    return Texture2D.fromPixels(pixels, size, size);
  }

  /// Builds the billowing 8x8 wind-bellied lug sail `MeshData` with dynamic
  /// traveling wind-ripple waves across the sail cloth and leech edge.
  static MeshData _buildVintaLugSailMeshData({double time = 0.0}) {
    final yardAft = vm.Vector3(-0.15, 3.85, -1.65);
    final yardFwd = vm.Vector3(0.10, 4.95, 2.45);
    final boomAft = vm.Vector3(-0.10, 1.45, -1.55);
    final boomFwd = vm.Vector3(0.08, 1.85, 2.25);

    const cols = 8;
    const rows = 8;
    const vertexCount = (rows + 1) * (cols + 1);
    final positions = Float32List(vertexCount * 3);
    final normals = Float32List(vertexCount * 3);
    final texCoords = Float32List(vertexCount * 2);
    final indices = <int>[];

    var pOut = 0;
    var nOut = 0;
    var uvOut = 0;
    for (var r = 0; r <= rows; r++) {
      final v = r / rows;
      final sinV = math.sin(v * math.pi);
      // Pin top (v=1 yard) and bottom (v=0 boom) spars while allowing the cloth
      // between them and along the aft/forward leech edges to ripple in the wind
      final sparFreedom = 0.22 + 0.78 * sinV;

      for (var c = 0; c <= cols; c++) {
        final u = c / cols;
        final sinU = math.sin(u * math.pi);
        final bottomPos = boomAft + (boomFwd - boomAft) * u;
        final topPos = yardAft + (yardFwd - yardAft) * u;
        final basePos = bottomPos + (topPos - bottomPos) * v;

        // Traveling wind ripple wave moving aft (from u=1 bow toward u=0 leech)
        final wave1 = math.sin(u * 7.5 + time * 6.5 + v * 2.2);
        final wave2 = math.sin(u * 13.5 + time * 10.8 - v * 3.4);
        final leechWhip = (1.0 - u) * sinV * math.sin(time * 8.8 + v * 5.0) * 0.16;
        final clothRipple =
            (wave1 * 0.13 + wave2 * 0.055) * sparFreedom * (0.35 + 0.65 * sinU) +
            leechWhip;

        final belly = sinU * sinV * 0.58 + clothRipple;
        final pos = basePos + vm.Vector3(belly, clothRipple * 0.15, 0.06 * belly);

        final dWave = math.cos(u * 7.5 + time * 6.5 + v * 2.2) * 0.28 * sparFreedom;
        final n = vm.Vector3(
          1.0,
          -0.15 * math.cos(v * math.pi),
          -0.35 * math.cos(u * math.pi) - dWave,
        ).normalized();

        positions[pOut++] = pos.x;
        positions[pOut++] = pos.y;
        positions[pOut++] = pos.z;

        normals[nOut++] = n.x;
        normals[nOut++] = n.y;
        normals[nOut++] = n.z;

        texCoords[uvOut++] = u;
        texCoords[uvOut++] = 1.0 - v;
      }
    }

    const stride = cols + 1;
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final i00 = r * stride + c;
        final i10 = i00 + 1;
        final i01 = i00 + stride;
        final i11 = i01 + 1;
        indices
          ..add(i00)
          ..add(i10)
          ..add(i11)
          ..add(i00)
          ..add(i11)
          ..add(i01);
      }
    }

    return MeshData.build(
      positions: positions,
      normals: normals,
      texCoords: texCoords,
      indices: indices,
    );
  }

  /// Builds 3D swallowtail pennant flags & festive Zamboanga streamers mounted
  /// at the vinta's masthead, forward yard peak, aft yard tip, bow finial, and
  /// stern finial, actively waving and whipping in the wind at `time`.
  static MeshData _buildVintaPennantFlagsMeshData({double time = 0.0}) {
    final positions = <double>[];
    final normals = <double>[];
    final texCoords = <double>[];
    final indices = <int>[];

    void addSwallowtailPennant({
      required vm.Vector3 attachPoint,
      required double length,
      required double height,
      required double flutterAmp,
      required double uvOffsetV,
      required double phaseOffset,
    }) {
      const segs = 8;
      final baseVert = positions.length ~/ 3;

      for (var i = 0; i <= segs; i++) {
        final u = i / segs; // 0 at mast/pole, 1 at trailing swallowtail tip
        final taper = 1.0 - 0.62 * u;
        final halfH = height * 0.5 * taper;

        // Traveling wind-whip wave propagating from pole (u=0) to tip (u=1)
        final envelope = 0.30 * u + 0.70 * u * u;
        final phase1 = u * math.pi * 2.8 - time * 11.5 + phaseOffset;
        final phase2 = u * math.pi * 5.2 - time * 17.0 - phaseOffset * 0.7;
        final waveX =
            (math.sin(phase1) * flutterAmp +
                math.cos(phase2) * (flutterAmp * 0.38)) *
            envelope;
        final waveY =
            math.cos(u * math.pi * 2.2 - time * 9.0 + phaseOffset) *
            (0.11 * envelope);

        final z = attachPoint.z - u * length;
        final x = attachPoint.x + waveX;

        final yTop = attachPoint.y + halfH + 0.06 * u + waveY;
        final yBot = attachPoint.y - halfH + 0.06 * u + waveY;

        final dWaveDz = math.cos(phase1) * flutterAmp * 0.85 * u;
        final n = vm.Vector3(1.0, 0.0, dWaveDz).normalized();

        for (final isTop in [true, false]) {
          positions
            ..add(x)
            ..add(isTop ? yTop : yBot)
            ..add(z);
          normals
            ..add(n.x)
            ..add(n.y)
            ..add(n.z);
          texCoords
            ..add(u)
            ..add((uvOffsetV + (isTop ? 0.0 : 0.45)).clamp(0.0, 1.0));
        }
      }

      for (var i = 0; i < segs; i++) {
        final v00 = baseVert + i * 2;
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

    // 1. Upper yard peak grand regatta streamer
    addSwallowtailPennant(
      attachPoint: vm.Vector3(0.10, 4.98, 2.45),
      length: 1.65,
      height: 0.44,
      flutterAmp: 0.34,
      uvOffsetV: 0.05,
      phaseOffset: 0.0,
    );
    // 2. Masthead pennant flag
    addSwallowtailPennant(
      attachPoint: vm.Vector3(0.0, 4.68, 0.85),
      length: 1.35,
      height: 0.38,
      flutterAmp: -0.30,
      uvOffsetV: 0.28,
      phaseOffset: 1.4,
    );
    // 3. Aft yard tip pennant
    addSwallowtailPennant(
      attachPoint: vm.Vector3(-0.15, 3.85, -1.65),
      length: 1.25,
      height: 0.36,
      flutterAmp: 0.28,
      uvOffsetV: 0.52,
      phaseOffset: 2.7,
    );
    // 4. Bow okir finial festive flag
    addSwallowtailPennant(
      attachPoint: vm.Vector3(0.0, 0.92, 3.45),
      length: 0.95,
      height: 0.30,
      flutterAmp: 0.24,
      uvOffsetV: 0.15,
      phaseOffset: 3.9,
    );
    // 5. Stern okir finial festive flag
    addSwallowtailPennant(
      attachPoint: vm.Vector3(0.0, 0.88, -3.45),
      length: 1.05,
      height: 0.32,
      flutterAmp: -0.26,
      uvOffsetV: 0.40,
      phaseOffset: 5.1,
    );

    return MeshData.build(
      positions: Float32List.fromList(positions),
      normals: Float32List.fromList(normals),
      texCoords: Float32List.fromList(texCoords),
      indices: indices,
    );
  }

  /// Builds 14 symmetric arching pinnate coconut palm fronds + a central crown
  /// heart sheath anchored directly at the trunk top `(0.757355, 6.64, 0.45)`
  /// inside the coconut cluster, with progressive wind sway on the outer fronds
  /// so the leaf bases stay 100% connected to the trunk.
  static MeshData _buildWavingPalmFrondsMeshData({double time = 0.0}) {
    final positions = <double>[];
    final normals = <double>[];
    final texCoords = <double>[];
    final indices = <int>[];

    // Exact trunk top & coconut cluster center in palm_tree.glb after flutter_scene's
    // GltfCoordinatePolicy.bakeNative conversion (Vector3(x, y, -z)):
    // x = +0.75735557, y = 6.64, z = -0.45
    final crownX = math.sin(math.pi * 0.65) * 0.85;
    const crownY = 6.64;
    final crownZ = -(1.0 - math.cos(math.pi * 0.5)) * 0.45;
    final crown = vm.Vector3(crownX, crownY, crownZ);

    void addQuad(
      vm.Vector3 p0,
      vm.Vector3 p1,
      vm.Vector3 p2,
      vm.Vector3 p3,
    ) {
      final e1 = p1 - p0;
      final e2 = p3 - p0;
      var n = e1.cross(e2);
      if (n.length2 < 1e-10) {
        n = vm.Vector3(0, 1, 0);
      } else {
        n.normalize();
      }
      final base = positions.length ~/ 3;
      for (final p in [p0, p1, p2, p3]) {
        positions
          ..add(p.x)
          ..add(p.y)
          ..add(p.z);
        normals
          ..add(n.x)
          ..add(n.y)
          ..add(n.z);
      }
      texCoords.addAll(const <double>[0, 0, 1, 0, 1, 1, 0, 1]);
      indices
        ..add(base)
        ..add(base + 1)
        ..add(base + 2)
        ..add(base)
        ..add(base + 2)
        ..add(base + 3);
    }

    // 1. Central green crown heart / petiole sheath wrapping the top of the trunk
    //    between the coconuts (y = 6.48 .. 6.82) so all fronds visibly grow out of the trunk
    const hubSides = 8;
    const hubRBot = 0.16;
    const hubRTop = 0.26;
    for (var i = 0; i < hubSides; i++) {
      final a0 = (i / hubSides) * math.pi * 2.0;
      final a1 = ((i + 1) / hubSides) * math.pi * 2.0;
      final c0 = math.cos(a0), s0 = math.sin(a0);
      final c1 = math.cos(a1), s1 = math.sin(a1);
      final b0 = crown + vm.Vector3(c0 * hubRBot, -0.16, s0 * hubRBot);
      final b1 = crown + vm.Vector3(c1 * hubRBot, -0.16, s1 * hubRBot);
      final t0 = crown + vm.Vector3(c0 * hubRTop, 0.14, s0 * hubRTop);
      final t1 = crown + vm.Vector3(c1 * hubRTop, 0.14, s1 * hubRTop);
      final apex = crown + vm.Vector3(0.0, 0.24, 0.0);
      addQuad(b0, b1, t1, t0);
      addQuad(t0, t1, apex, apex);
    }

    // 2. 12 symmetric arching pinnate palm fronds (2 tiers of 6) rooted inside the crown hub
    const numFronds = 12;
    const archSteps = 7;

    for (var f = 0; f < numFronds; f++) {
      final isUpperTier = (f % 2 == 0);
      final azimuth = (f / numFronds) * math.pi * 2.0;
      final tierLift = isUpperTier ? 0.34 : 0.12;
      final frondLen = isUpperTier ? 2.75 : 3.05;
      final rootYOffset = isUpperTier ? 0.08 : -0.02;

      final dirX = math.cos(azimuth);
      final dirZ = math.sin(azimuth);
      final sideX = -dirZ;
      final sideZ = dirX;
      final frondPhase = f * 1.05;

      vm.Vector3 spineAt(double t) {
        final r = t * frondLen;
        // Balanced coconut palm arch: gentle rise from the trunk top then graceful droop
        final archY = rootYOffset +
            math.sin(t * math.pi * 0.72) * (0.38 + tierLift) -
            t * t * (isUpperTier ? 0.82 : 1.05);

        // Keep root stem (t <= 0.14) 100% locked inside the trunk crown hub;
        // outer frond (t > 0.14) bends and sways smoothly in the wind
        final effT = ((t - 0.14) / 0.86).clamp(0.0, 1.0);
        final flex = effT * effT;

        final gustWave =
            math.sin(time * 2.2 - t * 2.4 + frondPhase) * 0.22 +
            math.cos(time * 3.5 - t * 3.6 + frondPhase * 1.3) * 0.08;
        final sideSway =
            math.cos(time * 1.85 - t * 2.1 + frondPhase * 0.9) * 0.18 +
            math.sin(time * 4.0 - t * 3.0 - frondPhase) * 0.06;

        return crown +
            vm.Vector3(
              dirX * r + sideX * (sideSway * flex),
              archY + gustWave * flex,
              dirZ * r + sideZ * (sideSway * flex),
            );
      }

      for (var s = 0; s < archSteps; s++) {
        final t0 = s / archSteps;
        final t1 = (s + 1) / archSteps;

        final p0 = spineAt(t0);
        final p1 = spineAt(t1);
        // Taper width down to a tight petiole stem (0.06m) right at the trunk hub (t=0)
        final w0 = 0.06 + 0.46 * math.sin(t0 * 0.88 * math.pi);
        final w1 = 0.06 + 0.46 * math.sin(t1 * 0.88 * math.pi);

        // Delicate leaflet flutter along the outer pinnate blades
        final flutter0L =
            math.sin(time * 5.2 - t0 * 5.5 + frondPhase) * 0.055 * t0;
        final flutter1L =
            math.sin(time * 5.2 - t1 * 5.5 + frondPhase) * 0.055 * t1;
        final flutter0R =
            math.cos(time * 4.9 - t0 * 5.5 + frondPhase * 1.3) * 0.055 * t0;
        final flutter1R =
            math.cos(time * 4.9 - t1 * 5.5 + frondPhase * 1.3) * 0.055 * t1;

        final droop0 = w0 * 0.44;
        final droop1 = w1 * 0.44;

        final l0 = p0 + vm.Vector3(sideX * w0, -droop0 + flutter0L, sideZ * w0);
        final l1 = p1 + vm.Vector3(sideX * w1, -droop1 + flutter1L, sideZ * w1);
        final r0 =
            p0 + vm.Vector3(-sideX * w0, -droop0 + flutter0R, -sideZ * w0);
        final r1 =
            p1 + vm.Vector3(-sideX * w1, -droop1 + flutter1R, -sideZ * w1);

        addQuad(p0, p1, l1, l0);
        addQuad(r0, r1, p1, p0);
      }
    }

    return MeshData.build(
      positions: Float32List.fromList(positions),
      normals: Float32List.fromList(normals),
      texCoords: Float32List.fromList(texCoords),
      indices: indices,
    );
  }

  void _spawnFlyingBirdFlocks(Scene scene) {
    final bodyGeo = MeshGeometry.fromMeshData(_buildBirdBodyMeshData());
    final leftWingGeo = MeshGeometry.fromMeshData(
      _buildBirdWingMeshData(isLeft: true),
    );
    final rightWingGeo = MeshGeometry.fromMeshData(
      _buildBirdWingMeshData(isLeft: false),
    );

    // Coastal white sea gull / tern plumage
    final gullBodyMat = PhysicallyBasedMaterial()
      ..baseColorFactor = vm.Vector4(0.96, 0.97, 0.99, 1.0)
      ..roughnessFactor = 0.65
      ..metallicFactor = 0.0;
    final gullWingMat = PhysicallyBasedMaterial()
      ..baseColorFactor = vm.Vector4(0.86, 0.89, 0.94, 1.0)
      ..roughnessFactor = 0.68
      ..metallicFactor = 0.0;

    // Zamboanga Brahminy kite (banog) — white head/body with warm chestnut-amber wings
    final kiteWingMat = PhysicallyBasedMaterial()
      ..baseColorFactor = vm.Vector4(0.58, 0.27, 0.12, 1.0)
      ..roughnessFactor = 0.72
      ..metallicFactor = 0.0;

    final flocks = <({
      double cx,
      double cz,
      double alt,
      double rx,
      double rz,
      double speed,
      int count,
      bool isKite,
      bool fig8,
    })>[
      // Flock 1: Subtle pair of coastal gulls gliding between Sallangan and Baguias
      (
        cx: -18.0,
        cz: -52.0,
        alt: 18.5,
        rx: 42.0,
        rz: 34.0,
        speed: 0.24,
        count: 2,
        isKite: false,
        fig8: true,
      ),
      // Flock 2: Solitary sea gull circling near Baguias & Simaddang
      (
        cx: 65.0,
        cz: -95.0,
        alt: 20.0,
        rx: 48.0,
        rz: 38.0,
        speed: -0.22,
        count: 2,
        isKite: false,
        fig8: false,
      ),
      // Flock 3: Pair of Bisaya-Bisaya cliff thermal Brahminy kites (banog)
      (
        cx: 435.0,
        cz: -36.0,
        alt: 28.0,
        rx: 52.0,
        rz: 44.0,
        speed: 0.20,
        count: 2,
        isKite: true,
        fig8: false,
      ),
      // Flock 4: Pair of Sirommon crescent sandbar lagoon gulls
      (
        cx: 58.0,
        cz: -418.0,
        alt: 19.0,
        rx: 50.0,
        rz: 36.0,
        speed: -0.22,
        count: 2,
        isKite: false,
        fig8: true,
      ),
      // Flock 5: Solitary Kabugan ridge Brahminy kite
      (
        cx: -175.0,
        cz: -315.0,
        alt: 26.0,
        rx: 58.0,
        rz: 48.0,
        speed: 0.19,
        count: 1,
        isKite: true,
        fig8: false,
      ),
    ];

    var birdIdx = 0;
    for (var f = 0; f < flocks.length; f++) {
      final flock = flocks[f];
      final wingMat = flock.isKite ? kiteWingMat : gullWingMat;

      for (var i = 0; i < flock.count; i++) {
        final phase = (i / flock.count) * math.pi * 2.0 + f * 0.7;
        final radialJitter = 1.0 + (i.isEven ? 0.14 : -0.12) * ((i % 3) + 1);
        final altOffset = (i - flock.count * 0.5) * 1.4;
        final birdScale = flock.isKite
            ? 1.15 + (i % 3) * 0.10
            : 0.88 + (i % 3) * 0.08;

        final root = Node(
          name: 'sea_bird_${birdIdx}_root',
          mesh: Mesh(bodyGeo, gullBodyMat),
        );
        final leftWing = Node(
          name: 'sea_bird_${birdIdx}_lwing',
          mesh: Mesh(leftWingGeo, wingMat),
        );
        final rightWing = Node(
          name: 'sea_bird_${birdIdx}_rwing',
          mesh: Mesh(rightWingGeo, wingMat),
        );
        root
          ..add(leftWing)
          ..add(rightWing);
        scene.add(root);

        final bird = AmbientSeaBird(
          rootNode: root,
          leftWingNode: leftWing,
          rightWingNode: rightWing,
          centerX: flock.cx + (i % 2 == 0 ? 3.5 : -3.5),
          centerZ: flock.cz + (i % 3 == 0 ? 4.0 : -4.0),
          baseAltitude: flock.alt + altOffset,
          radiusX: flock.rx * radialJitter,
          radiusZ: flock.rz * radialJitter,
          angularSpeed: flock.speed * (0.94 + (i % 3) * 0.06),
          phaseOffset: phase,
          flapFrequency: flock.isKite ? 6.4 : 8.2 + (i % 3) * 0.6,
          scale: birdScale,
          figureEight: flock.fig8,
        );
        bird.update(0.0);
        birds.add(bird);
        birdIdx++;
      }
    }
  }

  /// Builds a sleek 3D sea bird torso/head/tail mesh facing `+Z`.
  static MeshData _buildBirdBodyMeshData() {
    // Vertices:
    // 0: Beak tip (0, 0.02, +0.58)
    // 1: Top head/back ridge (0, +0.13, +0.10)
    // 2: Belly keel (0, -0.10, +0.05)
    // 3: Left shoulder (+0.14, 0.02, +0.08)
    // 4: Right shoulder (-0.14, 0.02, +0.08)
    // 5: Tail root (0, 0.03, -0.38)
    // 6: Left forked tail tip (+0.16, 0.05, -0.64)
    // 7: Right forked tail tip (-0.16, 0.05, -0.64)
    final pts = <List<double>>[
      [0.0, 0.02, 0.58],
      [0.0, 0.13, 0.10],
      [0.0, -0.10, 0.05],
      [0.14, 0.02, 0.08],
      [-0.14, 0.02, 0.08],
      [0.0, 0.03, -0.38],
      [0.16, 0.05, -0.64],
      [-0.16, 0.05, -0.64],
    ];
    final tris = <List<int>>[
      // Upper forward head/back
      [0, 1, 3],
      [0, 4, 1],
      // Lower forward chin/breast
      [0, 3, 2],
      [0, 2, 4],
      // Upper aft back
      [1, 5, 3],
      [1, 4, 5],
      // Lower aft belly
      [2, 3, 5],
      [2, 5, 4],
      // Forked tail fan (double-sided)
      [5, 6, 7],
      [5, 7, 6],
    ];
    return _trianglesToMeshData(pts, tris);
  }

  /// Builds a swept, gull-cambered 3D wing mesh attached at the shoulder `(0, 0, 0)`.
  static MeshData _buildBirdWingMeshData({required bool isLeft}) {
    final s = isLeft ? 1.0 : -1.0;
    // Inner wing rises slightly to the wrist joint, outer primary feathers sweep back to the wingtip
    final pts = <List<double>>[
      // 0: Shoulder leading edge
      [s * 0.08, 0.02, 0.22],
      // 1: Shoulder trailing edge
      [s * 0.08, 0.00, -0.18],
      // 2: Mid-wing wrist leading edge (cambered upward)
      [s * 0.58, 0.09, 0.12],
      // 3: Mid-wing trailing edge
      [s * 0.54, 0.05, -0.24],
      // 4: Outer wingtip (swept back)
      [s * 1.22, -0.02, -0.28],
    ];
    final tris = isLeft
        ? <List<int>>[
            // Top surface
            [0, 1, 2],
            [1, 3, 2],
            [2, 3, 4],
            // Bottom surface
            [0, 2, 1],
            [1, 2, 3],
            [2, 4, 3],
          ]
        : <List<int>>[
            // Top surface
            [0, 2, 1],
            [1, 2, 3],
            [2, 4, 3],
            // Bottom surface
            [0, 1, 2],
            [1, 3, 2],
            [2, 3, 4],
          ];
    return _trianglesToMeshData(pts, tris);
  }

  static MeshData _trianglesToMeshData(
    List<List<double>> pts,
    List<List<int>> tris,
  ) {
    final positions = Float32List(tris.length * 9);
    var out = 0;
    for (final tri in tris) {
      for (var k = 0; k < 3; k++) {
        final p = pts[tri[k]];
        positions[out++] = p[0];
        positions[out++] = p[1];
        positions[out++] = p[2];
      }
    }
    return MeshData.build(positions: positions);
  }
}
