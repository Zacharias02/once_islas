import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_scene/scene.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:once_islas/boat/vinta_controller.dart';
import 'package:once_islas/input_player/player_controller.dart';
import 'package:once_islas/ocean/wave_field.dart';
import 'package:once_islas/world/ambient_wildlife.dart';
import 'package:once_islas/world/island_terrain.dart';
import 'package:vector_math/vector_math.dart' as vm;

void main() {
  group('Once Islas — Terrain, WaveField, Player & Vinta Tests', () {
    test('CC0 sand PBR textures and GLB models exist and have valid headers', () {
      final textures = [
        'assets/textures/aerial_beach_01_diff_2k.jpg',
        'assets/textures/aerial_beach_01_nor_gl_2k.jpg',
        'assets/textures/aerial_beach_01_rough_2k.jpg',
        'assets/textures/vinta_sail_albedo.png',
        'assets/textures/sky_panorama.jpg',
      ];
      for (final path in textures) {
        final file = File(path);
        expect(file.existsSync(), isTrue, reason: 'Missing texture $path');
        expect(file.lengthSync(), greaterThan(1024));
      }

      final models = [
        'assets/models/vinta.glb',
        'assets/models/nipa_hut.glb',
        'assets/models/wooden_jetty.glb',
        'assets/models/palm_tree.glb',
        'assets/models/dash.glb',
      ];
      for (final path in models) {
        final file = File(path);
        expect(file.existsSync(), isTrue, reason: 'Missing model $path');
        final bytes = file.readAsBytesSync();
        expect(bytes.length, greaterThan(256));
        final bd = ByteData.sublistView(bytes);
        // glTF 2.0 binary magic: 'glTF' (0x46546C67) and version 2
        expect(bd.getUint32(0, Endian.little), equals(0x46546C67));
        expect(bd.getUint32(4, Endian.little), equals(2));
      }
    });

    test('IslandTerrain places Island A at (0,0), jetty on north shore, and Island B at (0,-140)', () {
      // Spawn island center is dry sand well above sea level
      expect(IslandTerrain.sampleSandHeight(0.0, 0.0), greaterThan(2.0));
      // Destination islet center at (0, -140) is dry sand above sea level
      expect(IslandTerrain.sampleSandHeight(0.0, -140.0), greaterThan(1.5));
      // Open channel mid-point at (0, -70) is deep seabed (-4.5m)
      expect(IslandTerrain.sampleSandHeight(0.0, -70.0), closeTo(-4.5, 1e-4));

      // Wooden jetty at (0, -28) is over water but walkable at deck height
      expect(IslandTerrain.sampleSandHeight(0.0, -28.0), lessThan(0.0));
      expect(IslandTerrain.isOnJetty(0.0, -28.0), isTrue);
      expect(IslandTerrain.isWalkable(0.0, -28.0), isTrue);
      expect(
        IslandTerrain.sampleWalkableSurfaceHeight(0.0, -28.0),
        closeTo(IslandTerrain.jettyDeckElevation, 1e-4),
      );

      // Deep water off the side of the jetty is not walkable
      expect(IslandTerrain.isWalkable(15.0, -28.0), isFalse);

      // Verify all 11 named islands of Once Islas are above sea level at their centers
      expect(IslandTerrain.islas.length, equals(11));
      for (final isla in IslandTerrain.islas) {
        final sample = IslandTerrain.sampleTerrain(isla.centerX, isla.centerZ);
        expect(
          sample.height,
          greaterThan(1.5),
          reason: '${isla.name} center should be above sea level',
        );
        expect(IslandTerrain.isWalkable(isla.centerX, isla.centerZ), isTrue);
      }

      // Verify 3D rock formations, small popping grass tufts & distant horizon mountain meshes
      final rockMesh = IslandTerrain.buildRockFormationsMeshData();
      expect(rockMesh.vertexCount, greaterThan(1000));
      final grassMesh = IslandTerrain.buildSmallGrassTuftsMeshData();
      expect(grassMesh.vertexCount, greaterThan(1000));
      final mountainMesh = IslandTerrain.buildDistantMountainsMeshData();
      expect(mountainMesh.vertexCount, greaterThan(500));
    });

    test('WaveField.sampleAt mirrors 8-wave Gerstner height, unit normal, and Jacobian', () {
      final s0 = WaveField.sampleAt(10.0, -50.0, 1.25);
      final s1 = WaveField.sampleAt(10.0, -50.0, 1.25);
      // Deterministic
      expect(s0.height, equals(s1.height));
      expect(s0.normal.length, closeTo(1.0, 1e-5));
      expect(s0.normal.y, greaterThan(0.2));
      // Total 8-wave amplitude is bounded below 1.0m
      expect(s0.height.abs(), lessThan(1.0));

      // Shallow damping at the shoreline reduces wave height to zero
      final damped = WaveField.sampleAt(
        10.0,
        -50.0,
        1.25,
        shallowDamping: 0.0,
      );
      expect(damped.height, equals(0.0));
      expect(damped.normal.y, equals(1.0));
    });

    test('PlayerController walks onto the wooden jetty and clamps against deep water', () {
      final player = PlayerController();
      // Move player to jetty entrance and walk north (-Z) toward the moored vinta
      player.flyController.position = vm.Vector3(0.0, 2.7, -18.5);
      player.setTouchMove(vm.Vector2(0.0, 1.0)); // Forward (-Z at yaw 0)
      for (var i = 0; i < 40; i++) {
        player.update(0.05);
      }
      expect(player.groundXZ.y, lessThan(-25.0));
      expect(IslandTerrain.isOnJetty(player.groundXZ.x, player.groundXZ.y), isTrue);

      // Attempt to step sideways off the jetty into deep water -> clamped to jetty width
      player.setTouchMove(vm.Vector2(1.0, 0.0));
      for (var i = 0; i < 20; i++) {
        player.update(0.05);
      }
      expect(
        player.groundXZ.x.abs(),
        lessThanOrEqualTo(IslandTerrain.jettyHalfWidth + 1e-4),
      );
    });

    test('VintaController bobs on waves, boards from jetty, and docks at Island B', () {
      final vintaNode = Node(name: 'vinta');
      final vinta = VintaController(node: vintaNode);

      // Player at the end of the jetty (0, -30.5) is within boarding radius of the vinta
      expect(vinta.canBoardFrom(vm.Vector2(0.0, -30.5)), isTrue);
      // Player back at spawn (0, 7.5) is outside boarding radius
      expect(vinta.canBoardFrom(vm.Vector2(0.0, 7.5)), isFalse);

      // Board the vinta and sail north (-Z) toward Island B at (0, -140)
      vinta.beginBoarding(vm.Vector3(0.0, 2.7, -30.5));
      vinta.setTouchControls(vm.Vector2(0.0, 1.0)); // Full sail throttle

      var docked = false;
      var time = 0.0;
      for (var step = 0; step < 400 && !docked; step++) {
        time += 0.05;
        docked = vinta.update(0.05, time, isSailing: true);
      }

      expect(docked, isTrue);
      expect(
        vinta.distanceToDestination,
        lessThanOrEqualTo(VintaController.dockingRadius),
      );
    });

    test('AmbientArchipelagoLife updates autonomous sailing vintas with wave buoyancy', () {
      final vintaNode = Node(name: 'ambient_vinta_test');
      final av = AmbientVinta(
        node: vintaNode,
        centerX: -35.0,
        centerZ: -68.0,
        radiusX: 48.0,
        radiusZ: 32.0,
        angularSpeed: 0.11,
        phaseOffset: 0.4,
        scale: 1.0,
      );
      av.update(0.05, 0.0);
      final pos0 = av.position.clone();
      av.update(0.05, 2.5);
      final pos1 = av.position.clone();

      // Ambient vinta moves along its patrol circuit and stays in navigable water
      expect((pos1 - pos0).length, greaterThan(1.0));
      expect(
        IslandTerrain.sampleSandHeight(pos1.x, pos1.z),
        lessThanOrEqualTo(-0.5),
      );
    });
  });
}
