import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart';
import 'package:flutter_scene/audio.dart';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../audio/once_islas_audio_engine.dart';
import '../boat/vinta_controller.dart';
import '../camera/cinematic_montage_controller.dart';
import '../camera/drone_camera_controller.dart';
import '../input_player/player_controller.dart';
import 'ambient_wildlife.dart';
import 'banner_plane.dart';
import 'dash_ground_effects.dart';
import 'island_terrain.dart';

/// High-level state machine for the Once Islas open-world archipelago.
enum DemoPhase {
  /// Walking on any of the 11 islands, tidal sandbars, rock terraces, or jetties.
  walking,

  /// Sailing the vinta freely across the Once Islas archipelago.
  sailing,

  /// Exploring the entire 11-island Once Islas archipelago via the Aerial Drone Camera
  /// (supports both Autonomous 11-Islands Cinematic Tour and Manual 6-DOF Free-Flight).
  drone,

  /// Separate multi-shot Director's **Cinematic Montage** showcasing the 11 islands
  /// with choreographed low-angle beach dollies, vinta tracking shots, palm cranes,
  /// cliff reveals, letterbox framing, and smooth crossfades.
  montage,

  /// Viewing the Archipelago Completion / Summary overlay card.
  ended,
}

/// Atmosphere & lighting preset for Once Islas (`sunset` vs `daylight`).
enum TimeOfDayMode {
  /// Zamboanga golden-crimson sunset with half-setting sun disk on the ocean horizon.
  sunset,

  /// Tropical Zamboanga daylight with cerulean sky, turquoise lagoons & high sun.
  daylight,
}

/// Owns the `flutter_scene` `Scene`, environment lighting, 11-island open-world
/// terrain, 3D coastal rock formations & sea stacks, Poseidon ocean, island
/// props, 3rd-person Dash player controller, and vinta controller.
class IslandWorld extends ChangeNotifier {
  /// Horizon-level sunset sun direction (~0.9° above the ocean horizon so the
  /// solar disk sits half-submerged in the horizon), shared across the 360° sky
  /// panorama, `ocean.fmat`, and `island_terrain.fmat`.
  static final vm.Vector3 sunsetSunDirection = vm.Vector3(
    -0.32,
    0.016,
    -0.947,
  ).normalized();

  /// Shadow-casting directional light angle aligned with the setting sun azimuth
  /// (kept at a clean golden-hour elevation so long shadows project with zero
  /// grazing-angle shadow-map acne).
  static final vm.Vector3 _shadowSunDirection = vm.Vector3(
    -0.32,
    0.24,
    -0.916,
  ).normalized();

  /// Warm tropical daylight sun direction (~12.7° above the ocean horizon along
  /// the open strait azimuth so the sun rises/sets along a smooth vertical arc
  /// and stays clearly visible in the 3rd-person camera view).
  static final vm.Vector3 daylightSunDirection = vm.Vector3(
    -0.32,
    0.22,
    -0.921,
  ).normalized();

  final Scene scene = Scene();
  final OnceIslasAudioEngine audioEngine = OnceIslasAudioEngine();

  /// Background-music volume (0..2). The ambience plays at about 0.69 overall.
  static const double bgmVolume = 0.14;
  final PlayerController player = PlayerController();
  final DroneCameraController drone = DroneCameraController();
  final CinematicMontageController montage = CinematicMontageController();
  final AmbientArchipelagoLife ambientLife = AmbientArchipelagoLife();

  /// Three Google-coloured biplanes towing the "Google DevFest ZamPen 2026"
  /// banner on different loops and altitude bands.
  final List<BannerPlane> bannerPlanes = <BannerPlane>[
    BannerPlane(
      id: 0,
      startPhase: 0.4,
      altitude: 78.0,
      altitudeSwing: 10.0,
      speed: 38.0,
    ),
    BannerPlane(
      id: 1,
      startPhase: 3.3,
      direction: -1.0,
      altitude: 58.0,
      altitudeSwing: 8.0,
      loopScale: 0.72,
      speed: 34.0,
    ),
    BannerPlane(
      id: 2,
      startPhase: 5.6,
      altitude: 98.0,
      altitudeSwing: 9.0,
      loopScale: 1.12,
      speed: 42.0,
    ),
  ];
  final DashGroundEffects dashGroundEffects = DashGroundEffects();

  DemoPhase _phaseBeforeDrone = DemoPhase.walking;
  bool get isDroneActive => _phase == DemoPhase.drone;
  bool get isMontageActive => _phase == DemoPhase.montage;
  bool get isAudioMuted => audioEngine.isMuted;

  /// Toggles the ElevenLabs Once Islas ambient ocean/birds soundscape (`U` key or HUD Audio button).
  void toggleAudioMute() {
    audioEngine.toggleMute();
    _discoveryBannerText = audioEngine.isMuted
        ? 'Once Islas Ambient Soundscape Muted (Press U to Unmute)'
        : 'Once Islas Ambient Soundscape Active — Ocean Waves & Coastal Birds';
    _discoveryBannerTimer = 3.0;
    notifyListeners();
  }

  VintaController? vinta;
  PreprocessedSky? _skyMaterial;
  PreprocessedMaterial? _oceanMaterial;
  PreprocessedMaterial? _terrainMaterial;
  PhysicallyBasedMaterial? _mountainMaterial;
  PhysicallyBasedMaterial? _grassMaterial;
  final List<({PhysicallyBasedMaterial material, vm.Vector4 baseColor})>
  _propMaterials =
      <({PhysicallyBasedMaterial material, vm.Vector4 baseColor})>[];

  TimeOfDayMode _timeOfDay = TimeOfDayMode.daylight;
  TimeOfDayMode get timeOfDay => _timeOfDay;
  bool get isDaylight => _timeOfDay == TimeOfDayMode.daylight;

  /// Linear transition progress (`0.0` = Sunset, `1.0` = Tropical Daylight).
  double _daylightProgress = 1.0;
  double _targetDaylightProgress = 1.0;

  /// Seconds a sunset <-> daylight transition takes (slowed down in the montage).
  double _dayTransitionSeconds = 2.4;

  /// Smooth C1 Hermite-eased blend factor (`0.0` = Sunset, `1.0` = Tropical Daylight).
  double get daylightMix =>
      _daylightProgress * _daylightProgress * (3.0 - 2.0 * _daylightProgress);

  /// Active sun direction interpolated smoothly between Sunset and Tropical Daylight.
  vm.Vector3 get activeSunDirection {
    final mix = daylightMix;
    return ((sunsetSunDirection * (1.0 - mix)) + (daylightSunDirection * mix))
        .normalized();
  }

  DemoPhase _phase = DemoPhase.walking;
  DemoPhase get phase => _phase;

  bool _isReady = false;
  bool get isReady => _isReady;

  bool _canBoardVinta = false;
  bool get canBoardVinta => _canBoardVinta;

  bool _canDisembarkVinta = false;
  bool get canDisembarkVinta => _canDisembarkVinta;

  /// `true` while sailing close to another vinta the player can hop onto (`E`).
  bool _canSwitchVessel = false;
  bool get canSwitchVessel => _canSwitchVessel;

  /// The vessel currently driven by the player's `VintaController`.
  AmbientVinta? _activeVessel;
  AmbientVinta? _boardTarget;
  AmbientVinta? _switchTarget;

  DashLocomotionState _lastLocomotionState = DashLocomotionState.idle;
  bool _lastRunActive = false;

  double _elapsedSeconds = 0.0;
  double get elapsedSeconds => _elapsedSeconds;

  /// Set of discovered island IDs (`1..11`) across the Once Islas archipelago.
  final Set<int> discoveredIslaIds = <int>{1};

  /// Currently active or nearest island (`OnceIslaInfo`).
  OnceIslaInfo _currentIsla = IslandTerrain.islas.first;
  OnceIslaInfo get currentIsla => _currentIsla;

  /// Newly discovered island banner text (auto-clears after a few seconds).
  String? _discoveryBannerText;
  String? get discoveryBannerText => _discoveryBannerText;
  double _discoveryBannerTimer = 0.0;

  /// Active world position `(x, z)` of Dash, Vinta, Aerial Drone, or Cinematic Montage camera.
  vm.Vector2 get activeWorldXZ {
    if (_phase == DemoPhase.drone) {
      final p = drone.position;
      return vm.Vector2(p.x, p.z);
    }
    if (_phase == DemoPhase.montage) {
      final p = montage.position;
      return vm.Vector2(p.x, p.z);
    }
    if (_phase == DemoPhase.sailing && vinta != null) {
      final p = vinta!.position;
      return vm.Vector2(p.x, p.z);
    }
    return player.groundXZ;
  }

  /// Active heading in radians for the minimap compass indicator.
  double get activeHeadingRadians {
    if (_phase == DemoPhase.drone) {
      return drone.headingRadians;
    }
    if (_phase == DemoPhase.montage) {
      return montage.headingRadians;
    }
    if (_phase == DemoPhase.sailing && vinta != null) {
      return vinta!.heading;
    }
    final fwd = player.flyController.forward;
    return math.atan2(fwd.x, fwd.z);
  }

  /// Initializes `flutter_scene` GPU resources, builds the 11-island Once Islas
  /// archipelago terrain, 3D wave-cut rock formations, Poseidon ocean, and loads
  /// the `.glb` props, vinta, and Dash character in parallel.
  Future<void> initialize() async {
    await Scene.preload(physicalMaterials: true);

    // 1. Sunset sky panorama equirectangular environment & skybox + long golden-hour shadows
    final sunDirection = sunsetSunDirection;
    final sky = PhysicalSkySource(
      sunDirection: _shadowSunDirection,
      turbidity: 6.8,
      rayleighCoefficient: 2.8,
      mieCoefficient: 0.0085,
      mieEccentricity: 0.88,
    );

    scene.sunLight = SunLight(
      sky,
      color: vm.Vector3(1.0, 0.56, 0.24),
      intensity: 2.4,
      castsShadow: true,
      cacheStaticShadows: true,
      shadowCascadeCount: 4,
      shadowMapResolution: 2048,
      shadowMaxDistance: 140.0,
      shadowCascadeSplitLambda: 0.72,
      shadowDepthBias: 0.08,
      shadowNormalBias: 0.14,
      shadowSoftness: 0.06,
      shadowAmbientStrength: 0.22,
      contactShadows: false,
    );

    scene.environmentSettings = EnvironmentSettings(
      toneMapping: ToneMappingMode.aces,
      exposure: 1.0,
      bloomEnabled: false,
      bloomThreshold: 1.12,
      bloomIntensity: 0.12,
      bloomScatter: 0.70,
      ambientOcclusionEnabled: false,
      vignetteEnabled: true,
      vignetteIntensity: 0.18,
    );
    scene.sceneColorCaptureBatches = 1;

    // Launch all async asset loads in parallel
    final skyMatFuture = loadFmatSky('assets/materials/sky.fmat');
    final terrainMatFuture = loadFmatMaterial(
      'assets/materials/island_terrain.fmat',
    );
    final oceanMatFuture = loadFmatMaterial('assets/materials/ocean.fmat');
    final jettyFuture = _loadModelNode('assets/models/wooden_jetty.glb');
    final hutFuture = _loadModelNode('assets/models/nipa_hut.glb');
    final palmFuture = _loadModelNode('assets/models/palm_tree.glb');
    final vintaFuture = _loadModelNode('assets/models/vinta.glb');
    final dashFuture = _loadModelNode('assets/models/dash.glb');

    // 2. Build 11-Island Archipelago Terrain, 3D Coastal Rock Formations & Distant Horizon Mountains while I/O is in flight
    final terrainData = IslandTerrain.buildTerrainMeshData();
    final terrainGeometry = MeshGeometry.fromMeshData(terrainData);

    final rockData = IslandTerrain.buildRockFormationsMeshData();
    final rockGeometry = MeshGeometry.fromMeshData(rockData);

    final grassData = IslandTerrain.buildSmallGrassTuftsMeshData();
    final grassGeometry = MeshGeometry.fromMeshData(grassData);

    final mountainSectors = IslandTerrain.buildDistantMountainSectors();

    try {
      final skyMaterial = await skyMatFuture;
      skyMaterial.parameters
        ..setFloat('u_daylight', 0.0)
        ..setFloat('u_time', 0.0)
        ..setVec3('u_sun_dir', sunDirection);
      _skyMaterial = skyMaterial;
      scene.skybox = Skybox(skyMaterial);
      scene.skyEnvironment = SkyEnvironment(
        skyMaterial,
        refresh: SkyEnvironmentRefresh.manual,
        faceResolution: 64,
        equirectWidth: 256,
      );
    } catch (e) {
      debugPrint('Fallback to PhysicalSkySource: $e');
      scene.skybox = Skybox(sky);
      scene.skyEnvironment = SkyEnvironment(sky);
    }

    final terrainMaterial = await terrainMatFuture;
    terrainMaterial.parameters.setVec3('u_sun_dir', sunDirection);
    _terrainMaterial = terrainMaterial;

    final terrainNode = Node(
      name: 'islands_terrain',
      mesh: Mesh(terrainGeometry, terrainMaterial),
    )..shadowStatic = true;
    scene.add(terrainNode);

    final rockFormationsNode = Node(
      name: 'once_islas_rock_formations',
      mesh: Mesh(rockGeometry, terrainMaterial),
    )..shadowStatic = true;
    scene.add(rockFormationsNode);

    // Small popping 3D grass tufts & coastal dune grass blades across all 11 islands
    final grassMaterial = PhysicallyBasedMaterial()
      ..baseColorFactor = vm.Vector4(0.18, 0.64, 0.14, 1.0)
      ..emissiveFactor = vm.Vector4(0.03, 0.12, 0.02, 1.0)
      ..roughnessFactor = 0.65
      ..metallicFactor = 0.0
      ..doubleSided = true;
    _grassMaterial = grassMaterial;
    final grassTuftsNode = Node(
      name: 'once_islas_grass_tufts',
      mesh: Mesh(grassGeometry, grassMaterial),
    )..shadowStatic = true;
    scene.add(grassTuftsNode);

    // Distant horizon mountain range silhouettes (deep twilight plum-indigo catching golden sunset rim light)
    final mountainSilhouetteMat = PhysicallyBasedMaterial()
      ..baseColorFactor = vm.Vector4(0.15, 0.08, 0.18, 1.0)
      ..roughnessFactor = 0.92
      ..metallicFactor = 0.0;
    _mountainMaterial = mountainSilhouetteMat;
    for (var i = 0; i < mountainSectors.length; i++) {
      scene.add(
        Node(
            name: 'once_islas_distant_mountains_$i',
            mesh: Mesh(
              MeshGeometry.fromMeshData(mountainSectors[i]),
              mountainSilhouetteMat,
            ),
          )
          ..frustumCulled = false
          ..shadowCastingMode = ShadowCastingMode.off,
      );
    }

    // 3. Poseidon-inspired 16-Wave 3-Cascade Gerstner Ocean (.fmat) spanning the full archipelago
    final oceanMaterial = await oceanMatFuture;
    oceanMaterial.parameters.setVec3('u_sun_dir', sunDirection);
    _oceanMaterial = oceanMaterial;

    final oceanGeometry = PlaneGeometry(
      width: 1320.0,
      depth: 1180.0,
      segmentsX: 230,
      segmentsZ: 230,
    );
    final oceanNode =
        Node(
            name: 'ocean',
            localTransform: vm.Matrix4.translationValues(45.0, 0.0, -225.0),
            mesh: Mesh(oceanGeometry, oceanMaterial),
          )
          ..frustumCulled = false
          ..shadowCastingMode = ShadowCastingMode.off;
    scene.add(oceanNode);

    // 4. Static Archipelago Props (Wooden Jetties, Nipa Cottages & 75+ Tall Coconut Palms)
    final jettyNode = await jettyFuture;
    jettyNode
      ..name = 'wooden_jetty_sallangan'
      ..position = vm.Vector3(
        IslandTerrain.jettyCenterX,
        0.02,
        IslandTerrain.jettyStartZ,
      );
    _markSubtreeStaticShadow(jettyNode);
    scene.add(jettyNode);

    // Additional wooden landing pier at Sirommon Lagoon
    final sirommonJetty = jettyNode.clone()
      ..name = 'wooden_jetty_sirommon'
      ..position = vm.Vector3(72.0, 0.02, -412.0)
      ..rotation = vm.Quaternion.axisAngle(vm.Vector3(0, 1, 0), 1.15);
    _markSubtreeStaticShadow(sirommonJetty);
    scene.add(sirommonJetty);

    // Full-sized Nipa Cottages across key islands of Once Islas
    final hutTemplate = await hutFuture;
    const hutPlacements = IslandTerrain.hutPlacements;

    for (var i = 0; i < hutPlacements.length; i++) {
      final h = hutPlacements[i];
      final hy = math.max(0.25, IslandTerrain.sampleSandHeight(h.x, h.z));
      final hut = (i == 0 ? hutTemplate : hutTemplate.clone())
        ..name = 'nipa_hut_$i'
        ..position = vm.Vector3(h.x, hy, h.z)
        ..rotation = vm.Quaternion.axisAngle(vm.Vector3(0, 1, 0), h.yaw)
        ..scale = vm.Vector3.all(h.scale);
      _markSubtreeStaticShadow(hut);
      scene.add(hut);
    }

    // Scatter tall tropical coconut palm groves across all 11 sized-up islands
    // with wind-swaying coconut palm leaves
    final palmTemplate = await palmFuture;
    ambientLife.equipAnimatedPalmFronds(palmTemplate);
    const palmPlacements = IslandTerrain.palmPlacements;

    for (var i = 0; i < palmPlacements.length; i++) {
      final p = palmPlacements[i];
      final py = math.max(0.10, IslandTerrain.sampleSandHeight(p.x, p.z));
      final palm = palmTemplate.clone()
        ..name = 'palm_$i'
        ..position = vm.Vector3(p.x, py, p.z)
        ..rotation = vm.Quaternion.axisAngle(vm.Vector3(0, 1, 0), p.yaw)
        ..scale = vm.Vector3.all(p.scale);
      _markSubtreeStaticShadow(palm);
      scene.add(palm);
    }

    // 5. Vinta Outrigger Sailboat moored at the jetty end on Sallangan
    final vintaNode = await vintaFuture;
    vintaNode.name = 'vinta';
    _trackPropMaterials(vintaNode);
    scene.add(vintaNode);
    vinta = VintaController(node: vintaNode);

    // 6. Ambient Fleet of 10 Sailing Vintas + 9 Flying Sea Birds in the Sky
    ambientLife.populate(scene: scene, vintaTemplate: vintaNode);

    // 6b. Banner-towing plane circling the archipelago
    for (final plane in bannerPlanes) {
      try {
        await plane.attach(scene);
      } catch (e) {
        debugPrint('Banner plane failed to load: $e');
      }
    }

    // The player's own boat is a regular vessel too, so it can be left behind
    // and any other vinta can be boarded instead.
    final playerBoat = AmbientVinta.moored(
      node: vintaNode,
      x: VintaController.mooredPosition.x,
      z: VintaController.mooredPosition.z,
      heading: math.pi,
      scale: VintaController.vintaScale,
    )..controlled = true;
    ambientLife.playerBoat = playerBoat;
    _activeVessel = playerBoat;
    _moorSomeFleetVessels();

    // 7. Third-Person Dash Character (assets/models/dash.glb) with skeletal animations
    //    + Sand Footprints & Shallow Shore Water Splashes/Ripples
    final dashNode = await dashFuture;
    player.attachCharacterNode(dashNode);
    scene.add(dashNode);

    dashGroundEffects.attachToScene(scene);
    player.onFootstep =
        ({
          required double footX,
          required double footY,
          required double footZ,
          required double yaw,
          required bool isLeft,
          required vm.Vector3 groundNormal,
        }) {
          if (_phase == DemoPhase.walking) {
            dashGroundEffects.onDashFootstep(
              footX: footX,
              footY: footY,
              footZ: footZ,
              yaw: yaw,
              isLeft: isLeft,
              groundNormal: groundNormal,
            );
          }
        };

    // 8. Attach `flutter_scene/audio.dart` AudioEngine & looping ClipAudioSource
    //    playing the ElevenLabs Once Islas ambient ocean & coastal birds soundscape
    final audioRootNode = Node(name: 'once_islas_audio_root')
      ..addComponent(audioEngine);
    final ambientBus = audioEngine.createBus('ambience')..volume = 0.90;
    final ambientSource = ClipAudioSource(
      asset: 'assets/audio/once_islas_ambience.wav',
      autoplay: true,
      looping: true,
      positional: false,
      volume: 0.90,
      bus: ambientBus,
    );
    final ambientNode = Node(name: 'once_islas_elevenlabs_ambience')
      ..addComponent(ambientSource);
    audioRootNode.add(ambientNode);

    // Background music: looped over the waves and birds. The track is mastered
    // about 22 dB hotter than the ambience clip, so its volume stays low enough
    // that the soundscape is still clearly audible underneath it.
    // Seamless loop: 2 s equal-power crossfade between repeats of the track.
    audioEngine.crossfadeLoopSeconds['assets/audio/once_islas_bgm.wav'] = 2.0;
    final musicBus = audioEngine.createBus('music')..volume = 1.0;
    final musicSource = ClipAudioSource(
      asset: 'assets/audio/once_islas_bgm.wav',
      autoplay: true,
      looping: true,
      positional: false,
      volume: bgmVolume,
      bus: musicBus,
    );
    final musicNode = Node(name: 'once_islas_bgm')..addComponent(musicSource);
    audioRootNode.add(musicNode);
    scene.add(audioRootNode);

    // Start in Tropical Daylight: snap the atmosphere there (no sunset->day transition).
    _applyInterpolatedAtmosphere(daylightMix);

    _isReady = true;
    notifyListeners();
  }

  Future<Node> _loadModelNode(String assetPath) async {
    try {
      return await loadScene(assetPath);
    } catch (_) {
      return await Node.fromGlbAsset(assetPath);
    }
  }

  void _markSubtreeStaticShadow(Node root) {
    root.shadowStatic = true;
    _trackPropMaterials(root);
    for (final child in root.children) {
      _markSubtreeStaticShadow(child);
    }
  }

  void _trackPropMaterials(Node root) {
    final mesh = root.mesh;
    if (mesh != null) {
      for (final prim in mesh.primitives) {
        final mat = prim.material;
        if (mat is PhysicallyBasedMaterial && mat.emissiveTexture == null) {
          final alreadyTracked = _propMaterials.any(
            (entry) => identical(entry.material, mat),
          );
          if (!alreadyTracked) {
            // Boost green palm fronds slightly toward peg-photo tropical palm green
            final c = mat.baseColorFactor.clone();
            if (c.g > c.r * 1.15 && c.g > c.b * 1.15) {
              c.r = (c.r * 1.10).clamp(0.0, 1.0);
              c.g = (c.g * 1.32).clamp(0.0, 1.0);
              c.b = (c.b * 0.85).clamp(0.0, 1.0);
              mat.baseColorFactor = c;
            }
            _propMaterials.add((material: mat, baseColor: c));
          }
        }
      }
    }
    for (final child in root.children) {
      _trackPropMaterials(child);
    }
  }

  /// Driven every frame by `SceneView.onTick`.
  void tick(Duration elapsed, double deltaSeconds) {
    if (!_isReady) return;
    _elapsedSeconds = elapsed.inMicroseconds / 1e6;
    _skyMaterial?.parameters.setFloat('u_time', _elapsedSeconds);
    _oceanMaterial?.parameters.setFloat('u_time', _elapsedSeconds);
    _terrainMaterial?.parameters.setFloat('u_time', _elapsedSeconds);
    ambientLife.update(deltaSeconds, _elapsedSeconds);
    for (final plane in bannerPlanes) {
      plane.update(deltaSeconds, _elapsedSeconds);
    }
    dashGroundEffects.update(deltaSeconds, _elapsedSeconds);

    var shouldNotify = false;

    // Smoothly animate the scene transition between Sunset (0.0) and Tropical Daylight (1.0)
    if ((_daylightProgress - _targetDaylightProgress).abs() > 1e-4) {
      final step = (deltaSeconds / _dayTransitionSeconds).clamp(0.002, 0.25);
      if (_daylightProgress < _targetDaylightProgress) {
        _daylightProgress = math.min(
          _targetDaylightProgress,
          _daylightProgress + step,
        );
      } else {
        _daylightProgress = math.max(
          _targetDaylightProgress,
          _daylightProgress - step,
        );
      }
      _applyInterpolatedAtmosphere(daylightMix);
      shouldNotify = true;
    }
    if (_discoveryBannerTimer > 0.0) {
      _discoveryBannerTimer -= deltaSeconds;
      if (_discoveryBannerTimer <= 0.0 && _discoveryBannerText != null) {
        _discoveryBannerText = null;
        shouldNotify = true;
      }
    }

    final vintaCtrl = vinta;
    if (_phase == DemoPhase.walking) {
      player.update(deltaSeconds);
      _pushPlayerOutOfVessels();
      final loco = player.locomotionState;
      final runAct = player.isRunActive;
      if (loco != _lastLocomotionState || runAct != _lastRunActive) {
        _lastLocomotionState = loco;
        _lastRunActive = runAct;
        shouldNotify = true;
      }
      if (vintaCtrl != null) {
        vintaCtrl.update(deltaSeconds, _elapsedSeconds, isSailing: false);
        final nearBoat = _updateBoardTarget();
        if (nearBoat != _canBoardVinta) {
          _canBoardVinta = nearBoat;
          shouldNotify = true;
        }
      }
      if (_canDisembarkVinta || _canSwitchVessel) {
        _canDisembarkVinta = false;
        _canSwitchVessel = false;
        shouldNotify = true;
      }
    } else if (_phase == DemoPhase.sailing) {
      if (vintaCtrl != null) {
        vintaCtrl.update(deltaSeconds, _elapsedSeconds, isSailing: true);
        player.syncAboardVinta(
          deckWorldPosition: vintaCtrl.helmDeckPosition,
          deckWorldRotation: vintaCtrl.dashDeckRotation,
        );
        final canLand = vintaCtrl.canDisembark;
        if (canLand != _canDisembarkVinta) {
          _canDisembarkVinta = canLand;
          shouldNotify = true;
        }
        final canSwitch = _updateSwitchTarget();
        if (canSwitch != _canSwitchVessel) {
          _canSwitchVessel = canSwitch;
          shouldNotify = true;
        }
      }
    } else if (_phase == DemoPhase.drone) {
      drone.update(deltaSeconds);
      shouldNotify = true; // Keep live drone HUD telemetry (altitude, speed, pitch, compass) at 60 FPS
      if (vintaCtrl != null) {
        vintaCtrl.update(deltaSeconds, _elapsedSeconds, isSailing: false);
        if (_phaseBeforeDrone == DemoPhase.sailing) {
          player.syncAboardVinta(
            deckWorldPosition: vintaCtrl.helmDeckPosition,
            deckWorldRotation: vintaCtrl.dashDeckRotation,
          );
        }
      }
    } else if (_phase == DemoPhase.montage) {
      final prevShot = montage.currentShotIndex;
      montage.update(deltaSeconds);
      final shot = montage.currentShot;
      if (montage.currentShotIndex != prevShot) {
        _currentIsla = montage.activeIsla;
        discoveredIslaIds.add(_currentIsla.id);
        _enterMontageShot(shot);
      }
      shouldNotify = true; // Keep montage timeline bar & crossfade curtain smooth at 60 FPS
      if (vintaCtrl != null) {
        vintaCtrl.update(
          deltaSeconds,
          _elapsedSeconds,
          isSailing: _montageInSailing,
        );
        if (_montageInSailing) {
          player.syncAboardVinta(
            deckWorldPosition: vintaCtrl.helmDeckPosition,
            deckWorldRotation: vintaCtrl.dashDeckRotation,
          );
        } else if (!_montageDashStaged &&
            _phaseBeforeDrone == DemoPhase.sailing) {
          player.syncAboardVinta(
            deckWorldPosition: vintaCtrl.helmDeckPosition,
            deckWorldRotation: vintaCtrl.dashDeckRotation,
          );
        }
      }
      _driveMontageShot(shot, deltaSeconds);
    } else if (_phase == DemoPhase.ended) {
      if (vintaCtrl != null) {
        vintaCtrl.update(deltaSeconds, _elapsedSeconds, isSailing: false);
        player.syncAboardVinta(
          deckWorldPosition: vintaCtrl.helmDeckPosition,
          deckWorldRotation: vintaCtrl.dashDeckRotation,
        );
      }
    }

    _syncActiveVessel();
    _resolveVesselCollisions();

    // Update ocean shader Kelvin wake & ripple uniforms for player vinta + all 10 fleet vintas
    final oceanMat = _oceanMaterial;
    if (oceanMat != null) {
      if (vintaCtrl != null) {
        final bp = vintaCtrl.position;
        final bh = vintaCtrl.heading;
        final activeSpeed = (_phase == DemoPhase.sailing)
            ? vintaCtrl.speed
            : 0.45;
        oceanMat.parameters.setVec4(
          'u_boat_pos_speed',
          vm.Vector4(bp.x, bp.y, bp.z, activeSpeed),
        );
        oceanMat.parameters.setVec3(
          'u_boat_forward',
          vm.Vector3(math.sin(bh), 0.0, math.cos(bh)),
        );
      }

      final npcVintas = ambientLife.vintas;
      for (var i = 0; i < 10 && i < npcVintas.length; i++) {
        final npc = npcVintas[i];
        final scaleRatio = npc.scale / VintaController.vintaScale;
        final sinH = math.sin(npc.heading) * scaleRatio;
        final cosH = math.cos(npc.heading) * scaleRatio;
        // Anchored or player-driven boats don't leave a sailing wake.
        final hidden = npc.controlled || npc.isMoored;
        oceanMat.parameters.setVec4(
          'u_npc_boat_$i',
          vm.Vector4(
            hidden ? 100000.0 : npc.position.x,
            hidden ? 100000.0 : npc.position.z,
            sinH,
            cosH,
          ),
        );
      }

      // Pass Dash's shoreline position & walking speed for shallow water wading ripples
      if (_phase == DemoPhase.walking) {
        final dXZ = player.groundXZ;
        final dY = player.groundY;
        oceanMat.parameters.setVec4(
          'u_dash_pos_speed',
          vm.Vector4(dXZ.x, dY, dXZ.y, 1.5),
        );
      } else {
        oceanMat.parameters.setVec4(
          'u_dash_pos_speed',
          vm.Vector4(0.0, -10.0, 0.0, 0.0),
        );
      }
    }

    // Track nearest & newly discovered islands across Once Islas
    final posXZ = activeWorldXZ;
    final nearest = IslandTerrain.findNearestIsla(posXZ.x, posXZ.y);
    if (nearest.id != _currentIsla.id) {
      _currentIsla = nearest;
      shouldNotify = true;
    }

    final activeIsla = IslandTerrain.findActiveIsla(
      posXZ.x,
      posXZ.y,
      extraMargin: 24.0,
    );
    if (activeIsla != null && !discoveredIslaIds.contains(activeIsla.id)) {
      discoveredIslaIds.add(activeIsla.id);
      _discoveryBannerText =
          'Discovered ${activeIsla.name} (${discoveredIslaIds.length}/11 Once Islas) — ${activeIsla.subtitle}';
      _discoveryBannerTimer = 5.5;
      shouldNotify = true;
    }

    if (shouldNotify) {
      notifyListeners();
    }
  }

  /// Parks a few fleet vintas at anchor beside different islands.
  void _moorSomeFleetVessels() {
    const fleetIdx = <int>[1, 3, 5, 8];
    const islaIdx = <int>[1, 3, 5, 9];
    final placed = <vm.Vector2>[
      vm.Vector2(
        VintaController.mooredPosition.x,
        VintaController.mooredPosition.z,
      ),
    ];
    final fleet = ambientLife.vintas;
    for (var k = 0; k < fleetIdx.length; k++) {
      if (fleetIdx[k] >= fleet.length ||
          islaIdx[k] >= IslandTerrain.islas.length) {
        continue;
      }
      final isla = IslandTerrain.islas[islaIdx[k]];
      final spot = IslandTerrain.findOpenWaterMooring(isla, avoid: placed);
      final outX = spot.x - isla.centerX;
      final outZ = spot.z - isla.centerZ;
      // Bow points out to sea, ready to sail away.
      final heading = math.atan2(outX, outZ);
      final vessel = fleet[fleetIdx[k]]..mooredAt(spot.x, spot.z, heading);
      vessel.update(0.0, 0.0);
      placed.add(vm.Vector2(spot.x, spot.z));
    }
  }

  double _hullDistance(AmbientVinta v, double x, double z) {
    final k = v.scale / 1.85;
    var best = double.infinity;
    for (final t in const <double>[-4.0, 0.0, 4.0]) {
      final px = v.position.x + math.sin(v.heading) * t * k;
      final pz = v.position.z + math.cos(v.heading) * t * k;
      final d = math.sqrt((px - x) * (px - x) + (pz - z) * (pz - z));
      if (d < best) best = d;
    }
    return best;
  }

  /// Finds the boat Dash can step onto from the beach (any vinta, moored or sailing).
  bool _updateBoardTarget() {
    final p = player.groundXZ;
    AmbientVinta? best;
    var bestD = 7.0;
    for (final v in ambientLife.allVessels) {
      final d = _hullDistance(v, p.x, p.y);
      if (d < bestD) {
        bestD = d;
        best = v;
      }
    }
    _boardTarget = best;
    return best != null;
  }

  /// While sailing: finds another vinta close enough to hop onto.
  bool _updateSwitchTarget() {
    final active = vinta;
    if (active == null) return false;
    final ap = active.position;
    AmbientVinta? best;
    var bestD = 12.0;
    for (final v in ambientLife.allVessels) {
      if (v == _activeVessel) continue;
      final dx = v.position.x - ap.x;
      final dz = v.position.z - ap.z;
      final d = math.sqrt(dx * dx + dz * dz);
      if (d < bestD) {
        bestD = d;
        best = v;
      }
    }
    _switchTarget = best;
    return best != null;
  }

  void _syncActiveVessel() {
    final ctrl = vinta;
    final av = _activeVessel;
    if (ctrl == null || av == null) return;
    av.position = ctrl.position;
    av.heading = ctrl.heading;
  }

  /// Hands the helm over to [next]; the vessel that was driven stays anchored where it is.
  void _switchVessel(AmbientVinta next) {
    final ctrl = vinta;
    if (ctrl == null) return;
    final prev = _activeVessel;
    if (prev != null && prev != next) {
      _syncActiveVessel();
      prev.moorHere();
    }
    next.controlled = true;
    ctrl.adoptVessel(
      newNode: next.node,
      scale: next.scale,
      newPosition: next.position,
      newHeading: next.heading,
    );
    _activeVessel = next;
  }

  /// Keeps Dash from walking through (or onto) any boat's hull and outriggers.
  void _pushPlayerOutOfVessels() {
    final p = player.groundXZ;
    for (final v in ambientLife.allVessels) {
      final k = v.scale / 1.85;
      final sinH = math.sin(v.heading);
      final cosH = math.cos(v.heading);
      final dx = p.x - v.position.x;
      final dz = p.y - v.position.z;
      // Local axes: forward (bow) and right (outrigger side)
      final lf = dx * sinH + dz * cosH;
      final lr = dx * cosH - dz * sinH;
      final hl = 5.8 * k + 0.4;
      final hw = 4.2 * k + 0.4;
      if (lf.abs() >= hl || lr.abs() >= hw) continue;
      final penF = hl - lf.abs();
      final penR = hw - lr.abs();
      double pf = 0.0;
      double pr = 0.0;
      if (penF < penR) {
        pf = (lf >= 0 ? 1.0 : -1.0) * penF;
      } else {
        pr = (lr >= 0 ? 1.0 : -1.0) * penR;
      }
      player.pushOut(pf * sinH + pr * cosH, pf * cosH - pr * sinH);
      return;
    }
  }

  void _pushVessel(AmbientVinta v, double dx, double dz) {
    if (v.controlled) {
      vinta?.nudge(dx, dz);
    } else if (!v.isMoored) {
      v.avoidOffset.x += dx;
      v.avoidOffset.y += dz;
      final len = v.avoidOffset.length;
      if (len > 24.0) v.avoidOffset.scale(24.0 / len);
    }
  }

  /// Circle-vs-circle hull collisions between every pair of vessels. Moored
  /// boats stay put; moving boats (including the one the player drives) are pushed apart.
  void _resolveVesselCollisions() {
    final vessels = ambientLife.allVessels;
    for (var i = 0; i < vessels.length; i++) {
      for (var j = i + 1; j < vessels.length; j++) {
        final a = vessels[i];
        final b = vessels[j];
        final dx = b.position.x - a.position.x;
        final dz = b.position.z - a.position.z;
        final minD = a.collisionRadius + b.collisionRadius;
        final d2 = dx * dx + dz * dz;
        if (d2 >= minD * minD) continue;
        final d = math.sqrt(d2);
        final nx = d > 1e-3 ? dx / d : 1.0;
        final nz = d > 1e-3 ? dz / d : 0.0;
        final overlap = minD - d;
        final ma = (a.controlled || !a.isMoored) ? 1.0 : 0.0;
        final mb = (b.controlled || !b.isMoored) ? 1.0 : 0.0;
        final total = ma + mb;
        if (total == 0.0) continue;
        _pushVessel(a, -nx * overlap * ma / total, -nz * overlap * ma / total);
        _pushVessel(b, nx * overlap * mb / total, nz * overlap * mb / total);
      }
    }
  }

  /// Handles pressing `E` (or tapping the HUD action button) to board the vinta
  /// or anchor & disembark onto any of the 11 islands, sandbars, or rock terraces.
  void triggerInteract() {
    final vintaCtrl = vinta;
    if (vintaCtrl == null) return;

    if (_phase == DemoPhase.walking && _canBoardVinta) {
      final target = _boardTarget;
      if (target != null && target != _activeVessel) _switchVessel(target);
      _phase = DemoPhase.sailing;
      _canBoardVinta = false;
      _boardTarget = null;
      vintaCtrl.beginBoarding(player.thirdPersonCameraPosition);
      player.syncAboardVinta(
        deckWorldPosition: vintaCtrl.helmDeckPosition,
        deckWorldRotation: vintaCtrl.dashDeckRotation,
      );
      notifyListeners();
    } else if (_phase == DemoPhase.sailing &&
        _canSwitchVessel &&
        _switchTarget != null) {
      // Hop from the current vinta onto the one alongside
      final startEye = vintaCtrl.buildSailingCamera().position;
      _switchVessel(_switchTarget!);
      vintaCtrl.beginBoarding(startEye);
      player.syncAboardVinta(
        deckWorldPosition: vintaCtrl.helmDeckPosition,
        deckWorldRotation: vintaCtrl.dashDeckRotation,
      );
      _canSwitchVessel = false;
      _switchTarget = null;
      _canDisembarkVinta = vintaCtrl.canDisembark;
      notifyListeners();
    } else if (_phase == DemoPhase.sailing && _canDisembarkVinta) {
      // Anchor the vinta and hop Dash onto the nearest walkable beach, sandbar, or rock shelf
      final boatPos = vintaCtrl.position;
      final landingXZ = IslandTerrain.findNearestWalkableLanding(
        boatPos.x,
        boatPos.z,
      );
      final toShoreYaw = math.atan2(
        -(landingXZ.x - boatPos.x),
        -(landingXZ.y - boatPos.z),
      );
      player.teleportTo(landingXZ.x, landingXZ.y, facingYaw: toShoreYaw);
      _phase = DemoPhase.walking;
      _canDisembarkVinta = false;
      _canSwitchVessel = false;
      _canBoardVinta = _updateBoardTarget();
      notifyListeners();
    }
  }

  /// Toggles the Aerial Drone Camera mode (`V` key or HUD Drone button),
  /// launching an autonomous 11-island aerial tour or returning to Dash/Vinta.
  void toggleDroneMode() {
    if (_phase == DemoPhase.drone) {
      drone.releaseInput();
      _phase = _phaseBeforeDrone;
      _discoveryBannerText = (_phase == DemoPhase.sailing)
          ? 'Exited Drone Cam — Returned to Vinta Helm'
          : 'Exited Drone Cam — Returned to Dash on ${_currentIsla.name}';
      _discoveryBannerTimer = 3.5;
      notifyListeners();
      return;
    }

    if (_phase != DemoPhase.montage) {
      _phaseBeforeDrone = (_phase == DemoPhase.sailing)
          ? DemoPhase.sailing
          : DemoPhase.walking;
    }
    final activeCam = buildActiveCamera();
    final lookTarget = (_phaseBeforeDrone == DemoPhase.sailing && vinta != null)
        ? vinta!.position
        : player.eyePosition;

    _phase = DemoPhase.drone;
    drone.activate(
      startCameraPos: activeCam.position,
      startLookTarget: lookTarget,
      currentIsla: _currentIsla,
    );
    _discoveryBannerText = 'Drone Cam Launched — 11-Islands Aerial Tour (Press P: Free-Flight • [ / ]: Skip Island • V: Exit)';
    _discoveryBannerTimer = 5.0;
    notifyListeners();
  }

  // ---------------------------------------------------------------------
  // Cinematic montage staging (Dash walking, planes, sailing, sunset)
  // ---------------------------------------------------------------------
  _MontageSaved? _montageSaved;
  double _montageLookAccum = 0.0;
  bool _montageDashStaged = false;
  bool _montageInSailing = false;

  /// Straight 18 m beach strip on the Baguias shore (sea to the north).
  static final vm.Vector2 _walkStart = vm.Vector2(16.0, -182.0);
  static final vm.Vector2 _walkDir = vm.Vector2(1.0, 0.0);

  /// Where Dash stands to watch the sun set.
  static final vm.Vector2 _sunsetSpot = vm.Vector2(-32.0, -188.0);

  /// Open-water start for the sailing shots (the vinta sails east).
  static final vm.Vector2 _sailStart = vm.Vector2(-60.0, -100.0);

  static const double _lookSensitivity = 0.0042;

  void _setDaylightInstant() {
    _timeOfDay = TimeOfDayMode.daylight;
    _daylightProgress = 1.0;
    _targetDaylightProgress = 1.0;
    _applyInterpolatedAtmosphere(daylightMix);
  }

  void _restoreTimeOfDayInstant(TimeOfDayMode mode) {
    _timeOfDay = mode;
    final day = mode == TimeOfDayMode.daylight;
    _daylightProgress = day ? 1.0 : 0.0;
    _targetDaylightProgress = _daylightProgress;
    _applyInterpolatedAtmosphere(daylightMix);
  }

  void _beginMontageStaging() {
    final v = vinta;
    final gp = player.groundXZ;
    _montageSaved = _MontageSaved(
      playerX: gp.x,
      playerZ: gp.y,
      playerFacing: player.facingYaw,
      vesselPos: v?.position ?? vm.Vector3.zero(),
      vesselHeading: v?.heading ?? 0.0,
      timeOfDay: _timeOfDay,
    );
    _montageLookAccum = 0.0;
    _montageDashStaged = false;
    _montageInSailing = false;
    _dayTransitionSeconds = 2.4;
    _setDaylightInstant();
  }

  void _endMontageStaging() {
    final s = _montageSaved;
    for (final plane in bannerPlanes) {
      plane.clearScript();
    }
    player.setTouchMove(vm.Vector2.zero());
    vinta?.setTouchControls(vm.Vector2.zero());
    _montageInSailing = false;
    _dayTransitionSeconds = 2.4;
    if (s != null) {
      vinta?.anchorAt(s.vesselPos.x, s.vesselPos.z, heading: s.vesselHeading);
      if (_montageLookAccum != 0.0) {
        player.look(Offset(-_montageLookAccum / _lookSensitivity, 0.0));
        _montageLookAccum = 0.0;
      }
      if (_phaseBeforeDrone != DemoPhase.sailing) {
        player.teleportTo(s.playerX, s.playerZ, facingYaw: s.playerFacing);
      }
      _restoreTimeOfDayInstant(s.timeOfDay);
    }
    _montageDashStaged = false;
    _montageSaved = null;
  }

  /// Turns the player camera (and therefore walk direction) to [targetYaw].
  void _montageAimPlayer(double targetYaw) {
    final f = player.flyController.forward;
    final current = math.atan2(-f.x, -f.z);
    var d = targetYaw - current;
    while (d > math.pi) {
      d -= 2.0 * math.pi;
    }
    while (d < -math.pi) {
      d += 2.0 * math.pi;
    }
    _montageLookAccum += d;
    player.look(Offset(d / _lookSensitivity, 0.0));
    // Let the smoothed look direction settle now (no movement input is held),
    // so a walk that starts straight away goes the right way.
    for (var i = 0; i < 40; i++) {
      player.flyController.update(1.0 / 60.0);
    }
  }

  void _montageStageWalk() {
    final yaw = math.atan2(-_walkDir.x, -_walkDir.y);
    // Start a little before the strip and pre-walk, so Dash is already in his
    // walking animation (not idle) on the first frame of the shot.
    const approach = 1.6;
    player.teleportTo(
      _walkStart.x - _walkDir.x * approach,
      _walkStart.y - _walkDir.y * approach,
      facingYaw: yaw,
    );
    _montageAimPlayer(yaw);
    player.setTouchMove(vm.Vector2(0.0, 1.0));
    for (var i = 0; i < 45; i++) {
      player.update(1.0 / 60.0);
    }
    _montageDashStaged = true;
  }

  void _montageStageSunset() {
    final sun = vm.Vector2(sunsetSunDirection.x, sunsetSunDirection.z)
      ..normalize();
    final yaw = math.atan2(-sun.x, -sun.y);
    player.teleportTo(_sunsetSpot.x, _sunsetSpot.y, facingYaw: yaw);
    _montageAimPlayer(yaw);
    _montageDashStaged = true;
    // Slow, cinematic daylight -> sunset
    _dayTransitionSeconds = 12.0;
    setTimeOfDay(TimeOfDayMode.sunset);
  }

  void _montageStageSailing() {
    final v = vinta;
    if (v == null) return;
    v.anchorAt(_sailStart.x, _sailStart.y, heading: math.pi / 2.0);
    v.setTouchControls(vm.Vector2(0.0, 0.12));
    _montageInSailing = true;
    _montageDashStaged = true;
  }

  /// Called whenever a new montage shot begins.
  void _enterMontageShot(MontageShot shot) {
    player.setTouchMove(vm.Vector2.zero());
    if (shot.shotNumber == 1) {
      // New loop of the montage: back to bright daylight
      _dayTransitionSeconds = 2.4;
      _setDaylightInstant();
    }
    if (shot.kind != MontageKind.plane) {
      for (final plane in bannerPlanes) {
        plane.clearScript();
      }
    }
    if (_montageInSailing && shot.kind != MontageKind.sailing) {
      _montageInSailing = false;
      vinta?.setTouchControls(vm.Vector2.zero());
      final s = _montageSaved;
      if (s != null) {
        vinta?.anchorAt(s.vesselPos.x, s.vesselPos.z, heading: s.vesselHeading);
      }
    }
    switch (shot.kind) {
      case MontageKind.path:
        if (shot.dashWalksBelow) _montageStageWalk();
      case MontageKind.dashWalk:
        _montageStageWalk();
      case MontageKind.dashSunset:
        _montageStageSunset();
      case MontageKind.sailing:
        _montageStageSailing();
      case MontageKind.plane:
        break;
    }
  }

  vm.Vector3 _montageCameraAboveGround(
    vm.Vector3 cam, {
    double clearance = 0.7,
  }) {
    final floorY = IslandTerrain.sampleSandHeight(cam.x, cam.z) + clearance;
    return vm.Vector3(cam.x, math.max(cam.y, floorY), cam.z);
  }

  /// Per-frame driving and camera framing for dynamic montage shots.
  void _driveMontageShot(MontageShot shot, double dt) {
    final u = montage.shotProgress;

    // Dash walking (also under the top-down rise)
    final walkingShot =
        shot.kind == MontageKind.dashWalk ||
        (shot.kind == MontageKind.path && shot.dashWalksBelow);
    if (walkingShot) {
      final gp = player.groundXZ;
      final along = (gp - _walkStart).dot(_walkDir);
      final go = along < 17.0;
      player.setTouchMove(go ? vm.Vector2(0.0, 1.0) : vm.Vector2.zero());
      player.update(dt);
    }

    switch (shot.kind) {
      case MontageKind.path:
        break;
      case MontageKind.dashWalk:
        final gp = player.groundXZ;
        final dash = vm.Vector3(gp.x, player.groundY, gp.y);
        final travel = vm.Vector3(_walkDir.x, 0.0, _walkDir.y);
        final land = vm.Vector3(0.0, 0.0, 1.0); // away from the sea (north)
        vm.Vector3 cam;
        vm.Vector3 look;
        if (shot.variant == 0) {
          cam =
              dash +
              land * (5.0 - 0.7 * u) +
              travel * (-1.0 + 2.0 * u) +
              vm.Vector3(0.0, 0.9, 0.0);
          look = dash + vm.Vector3(0.0, 1.15, 0.0) - land * 0.8 + travel * 0.6;
        } else {
          cam =
              dash -
              travel * 3.8 +
              land * 1.8 +
              vm.Vector3(0.0, 1.1 + 0.35 * u, 0.0);
          look = dash + travel * 16.0 - land * 8.0 + vm.Vector3(0.0, 1.6, 0.0);
        }
        montage.setDynamicCamera(_montageCameraAboveGround(cam), look);
      case MontageKind.dashSunset:
        player.update(dt);
        final gp = player.groundXZ;
        final dash = vm.Vector3(gp.x, player.groundY, gp.y);
        final sun = vm.Vector2(sunsetSunDirection.x, sunsetSunDirection.z)
          ..normalize();
        final toSun = vm.Vector3(sun.x, 0.0, sun.y);
        final lateral = vm.Vector3(toSun.z, 0.0, -toSun.x);
        final cam =
            dash -
            toSun * (4.4 - 1.4 * u) +
            lateral * (1.5 - 1.9 * u) +
            vm.Vector3(0.0, 1.3 + 0.25 * u, 0.0);
        // The camera sits a little above Dash (the beach rises inland), so tilt it
        // slightly down to keep Dash low in the frame with the sun above him.
        final tilt = -0.14 + 0.07 * u;
        final look = cam + toSun * 70.0 + vm.Vector3(0.0, 70.0 * tilt, 0.0);
        montage.setDynamicCamera(_montageCameraAboveGround(cam), look);
      case MontageKind.plane:
        final plane = bannerPlanes.first;
        if (shot.variant == 0) {
          final a = vm.Vector3(-130.0, 40.0, -292.0);
          final b = vm.Vector3(150.0, 44.0, -292.0);
          final pos = a + (b - a) * u;
          plane.setScript(pos, math.pi / 2.0);
          final camXZ = vm.Vector3(14.0 + 4.0 * u, 0.0, -176.0);
          final cam = vm.Vector3(
            camXZ.x,
            IslandTerrain.sampleSandHeight(camXZ.x, camXZ.z) + 1.6,
            camXZ.z,
          );
          montage.setDynamicCamera(cam, pos + vm.Vector3(-26.0, 0.0, 0.0));
        } else {
          final a = vm.Vector3(-90.0, 62.0, -250.0);
          final b = vm.Vector3(150.0, 66.0, -250.0);
          final pos = a + (b - a) * u;
          plane.setScript(pos, math.pi / 2.0);
          final phi = 0.7 + 1.7 * u;
          final cam =
              pos +
              vm.Vector3(
                math.cos(phi) * 38.0,
                8.0 + 4.0 * u,
                math.sin(phi) * 38.0,
              );
          montage.setDynamicCamera(cam, pos + vm.Vector3(-18.0, 0.0, 0.0));
        }
      case MontageKind.sailing:
        final v = vinta;
        if (v == null) break;
        final pos = v.position;
        final h = v.heading;
        final fwd = vm.Vector3(math.sin(h), 0.0, math.cos(h));
        final side = vm.Vector3(math.cos(h), 0.0, -math.sin(h));
        vm.Vector3 cam;
        vm.Vector3 look;
        if (shot.variant == 0) {
          cam =
              pos +
              fwd * 13.0 +
              side * (5.0 - 7.0 * u) +
              vm.Vector3(0.0, 1.0 + 0.6 * u, 0.0);
          look = pos + vm.Vector3(0.0, 2.6, 0.0);
        } else {
          cam =
              pos +
              side * (18.0 - 4.0 * u) +
              fwd * (-3.0 + 6.0 * u) +
              vm.Vector3(0.0, 3.0 + 9.0 * u, 0.0);
          look = pos + vm.Vector3(0.0, 2.0, 0.0) + fwd * 2.0;
        }
        montage.setDynamicCamera(
          _montageCameraAboveGround(cam, clearance: 0.9),
          look,
        );
    }
  }

  /// Toggles the separate Director's **Cinematic Montage** mode (`K` key or HUD
  /// Montage button), cycling through 12 choreographed multi-angle film shots
  /// across the 11 islands with widescreen letterbox bars and smooth crossfades.
  void toggleMontageMode() {
    if (_phase == DemoPhase.montage) {
      _endMontageStaging();
      _phase = _phaseBeforeDrone;
      _discoveryBannerText = (_phase == DemoPhase.sailing)
          ? 'Exited Cinematic Montage — Returned to Vinta Helm'
          : 'Exited Cinematic Montage — Returned to Dash on ${_currentIsla.name}';
      _discoveryBannerTimer = 3.5;
      notifyListeners();
      return;
    }

    if (_phase != DemoPhase.drone) {
      _phaseBeforeDrone = (_phase == DemoPhase.sailing)
          ? DemoPhase.sailing
          : DemoPhase.walking;
    } else {
      drone.releaseInput();
    }

    _phase = DemoPhase.montage;
    _beginMontageStaging();
    montage.activate(startIsla: _currentIsla);
    _currentIsla = montage.activeIsla;
    discoveredIslaIds.add(_currentIsla.id);
    _enterMontageShot(montage.currentShot);
    _discoveryBannerText = 'Cinematic Montage — 12 Choreographed Film Shots (Space: Pause • [ / ]: Prev/Next Shot • K: Exit)';
    _discoveryBannerTimer = 4.5;
    notifyListeners();
  }

  void montageNextShot() {
    if (_phase != DemoPhase.montage) return;
    montage.nextShot();
    _currentIsla = montage.activeIsla;
    discoveredIslaIds.add(_currentIsla.id);
    _enterMontageShot(montage.currentShot);
    notifyListeners();
  }

  void montagePreviousShot() {
    if (_phase != DemoPhase.montage) return;
    montage.previousShot();
    _currentIsla = montage.activeIsla;
    discoveredIslaIds.add(_currentIsla.id);
    _enterMontageShot(montage.currentShot);
    notifyListeners();
  }

  void toggleMontagePause() {
    if (_phase != DemoPhase.montage) return;
    montage.togglePause();
    notifyListeners();
  }

  /// Toggles the Drone Camera between Autonomous 11-Islands Cinematic Tour and Manual 6-DOF Free-Flight.
  void toggleDroneFlightMode() {
    if (_phase != DemoPhase.drone) return;
    drone.toggleFlightMode();
    _discoveryBannerText = drone.isAutoTour
        ? 'Drone Auto-Tour Engaged — Gliding across all 11 Once Islas Islands'
        : 'Drone Manual 6-DOF Free-Flight — WASD: Fly • Space/C: Altitude • Shift: Boost';
    _discoveryBannerTimer = 4.0;
    notifyListeners();
  }

  /// Cycles the Drone Auto-Tour speed (`1x` -> `2x` -> `3.5x`) and notifies HUD.
  void cycleDroneTourSpeed() {
    if (_phase != DemoPhase.drone) return;
    drone.cycleTourSpeed();
    notifyListeners();
  }

  /// Flies the drone directly to the next island in the 11-island sequence.
  void droneSkipToNextIsla() {
    if (_phase != DemoPhase.drone) return;
    drone.skipToNextIsla();
    _currentIsla = drone.activeIsla;
    discoveredIslaIds.add(_currentIsla.id);
    _discoveryBannerText =
        'Drone Flyover: Isla #${_currentIsla.id} ${_currentIsla.name} — ${_currentIsla.subtitle}';
    _discoveryBannerTimer = 4.0;
    notifyListeners();
  }

  /// Flies the drone directly to the previous island in the 11-island sequence.
  void droneSkipToPreviousIsla() {
    if (_phase != DemoPhase.drone) return;
    drone.skipToPreviousIsla();
    _currentIsla = drone.activeIsla;
    discoveredIslaIds.add(_currentIsla.id);
    _discoveryBannerText =
        'Drone Flyover: Isla #${_currentIsla.id} ${_currentIsla.name} — ${_currentIsla.subtitle}';
    _discoveryBannerTimer = 4.0;
    notifyListeners();
  }

  /// Flies the drone directly to a chosen island from the 11-Islands map.
  void droneFlyToIsla(OnceIslaInfo isla) {
    discoveredIslaIds.add(isla.id);
    _currentIsla = isla;
    if (_phase != DemoPhase.drone) {
      _phaseBeforeDrone = (_phase == DemoPhase.sailing)
          ? DemoPhase.sailing
          : DemoPhase.walking;
      final activeCam = buildActiveCamera();
      _phase = DemoPhase.drone;
      drone.activate(
        startCameraPos: activeCam.position,
        startLookTarget: vm.Vector3(
          isla.centerX,
          isla.peakHeight * 0.4,
          isla.centerZ,
        ),
        currentIsla: isla,
      );
    } else {
      drone.flyToIsla(isla);
    }
    _discoveryBannerText =
        'Drone Flyover: Isla #${isla.id} ${isla.name} — ${isla.subtitle}';
    _discoveryBannerTimer = 4.5;
    notifyListeners();
  }

  /// Fast-travels Dash & the vinta directly to any of the 11 Once Islas islands.
  void fastTravelToIsla(OnceIslaInfo isla, {bool arriveByVinta = false}) {
    final vintaCtrl = vinta;
    discoveredIslaIds.add(isla.id);
    _currentIsla = isla;
    _discoveryBannerText = 'Arrived at ${isla.name} — ${isla.subtitle}';
    _discoveryBannerTimer = 4.5;

    if (vintaCtrl != null) {
      final avoid = <vm.Vector2>[
        for (final v in ambientLife.allVessels)
          if (v != _activeVessel) vm.Vector2(v.position.x, v.position.z),
      ];
      final spot = IslandTerrain.findOpenWaterMooring(isla, avoid: avoid);
      // Outward = away from the island, so sailing off never runs into land.
      final outX = spot.x - isla.centerX;
      final outZ = spot.z - isla.centerZ;
      final outLen = math.max(1.0, math.sqrt(outX * outX + outZ * outZ));
      final heading = arriveByVinta
          ? math.atan2(outX / outLen, outZ / outLen)
          : math.atan2(-outX / outLen, -outZ / outLen);
      vintaCtrl.anchorAt(spot.x, spot.z, heading: heading);
    }

    if (arriveByVinta && vintaCtrl != null) {
      _phase = DemoPhase.sailing;
      _canBoardVinta = false;
      _canDisembarkVinta = vintaCtrl.canDisembark;
      player.syncAboardVinta(
        deckWorldPosition: vintaCtrl.helmDeckPosition,
        deckWorldRotation: vintaCtrl.dashDeckRotation,
      );
    } else {
      final walkXZ = IslandTerrain.findNearestWalkableLanding(
        isla.landingX,
        isla.landingZ,
      );
      final toCenterYaw = math.atan2(
        -(isla.centerX - walkXZ.x),
        -(isla.centerZ - walkXZ.y),
      );
      player.teleportTo(walkXZ.x, walkXZ.y, facingYaw: toCenterYaw);
      _phase = DemoPhase.walking;
      _canBoardVinta = vintaCtrl?.canBoardFrom(player.groundXZ) ?? false;
      _canDisembarkVinta = false;
    }

    notifyListeners();
  }

  /// Toggles smoothly between Zamboanga Sunset and Warm Tropical Daylight modes,
  /// animating the rising/setting sun, minimal daylight sunrays, sky horizon,
  /// directional lighting & shadows, distant mountains, ocean, and islands.
  Future<void> toggleTimeOfDay() async {
    final nextMode = _timeOfDay == TimeOfDayMode.sunset
        ? TimeOfDayMode.daylight
        : TimeOfDayMode.sunset;
    await setTimeOfDay(nextMode);
  }

  /// Starts a smooth animated scene transition to `TimeOfDayMode.sunset` or `TimeOfDayMode.daylight`.
  Future<void> setTimeOfDay(TimeOfDayMode mode) async {
    if (_timeOfDay == mode) return;
    _timeOfDay = mode;
    final day = mode == TimeOfDayMode.daylight;
    _targetDaylightProgress = day ? 1.0 : 0.0;

    _discoveryBannerText = day
        ? 'Transitioning to Tropical Daylight — Rising Sun, Sunrays & Emerald Lagoons'
        : 'Transitioning to Zamboanga Sunset — Setting Horizon Sun & Golden Reflections';
    _discoveryBannerTimer = 4.0;
    notifyListeners();
  }

  void _applyInterpolatedAtmosphere(double dayMix) {
    final shaderSunDir = activeSunDirection;
    // In Daylight, elevate the shadow-casting & direct-lighting sun angle (~48° overhead)
    // so beaches, sandbars, vintas, and palm trees are brightly lit from above instead of in back-shadow!
    final highSummerLightDir = vm.Vector3(-0.33, 0.62, -0.71).normalized();
    final shadowSunDir =
        ((_shadowSunDirection * (1.0 - dayMix)) + (highSummerLightDir * dayMix))
            .normalized();

    // 1. Update 360° GPU Skybox, Ocean & Island Terrain shader uniforms
    _skyMaterial?.parameters.setVec3('u_sun_dir', shaderSunDir);
    _skyMaterial?.parameters.setFloat('u_daylight', dayMix);
    _oceanMaterial?.parameters.setVec3('u_sun_dir', shaderSunDir);
    _oceanMaterial?.parameters.setFloat('u_daylight', dayMix);
    _terrainMaterial?.parameters.setVec3('u_sun_dir', shaderSunDir);
    _terrainMaterial?.parameters.setFloat('u_daylight', dayMix);

    // 2. Smoothly interpolate Distant 3D Horizon Mountain Ring, Grass Tufts & 3D Island Props
    _mountainMaterial
      ?..baseColorFactor = vm.Vector4(
        0.15 + (0.24 - 0.15) * dayMix,
        0.08 + (0.54 - 0.08) * dayMix,
        0.18 + (0.44 - 0.18) * dayMix,
        1.0,
      )
      ..emissiveFactor = vm.Vector4(
        0.03 * dayMix,
        0.08 * dayMix,
        0.06 * dayMix,
        1.0,
      );
    _grassMaterial
      ?..baseColorFactor = vm.Vector4(
        0.18 + (0.22 - 0.18) * dayMix,
        0.64 + (0.78 - 0.64) * dayMix,
        0.14 + (0.16 - 0.14) * dayMix,
        1.0,
      )
      ..emissiveFactor = vm.Vector4(
        0.03 + (0.06 - 0.03) * dayMix,
        0.12 + (0.20 - 0.12) * dayMix,
        0.02 + (0.04 - 0.02) * dayMix,
        1.0,
      );

    // Give palm trees, nipa huts, and wooden jetties warm sunlit daylight fill
    // so they never appear as dark silhouettes when looking toward the sun!
    final propBounce = 0.10 * dayMix;
    for (final entry in _propMaterials) {
      final c = entry.baseColor;
      entry.material.emissiveFactor = vm.Vector4(
        c.r * propBounce,
        c.g * propBounce,
        c.b * propBounce,
        1.0,
      );
    }

    // 3. Smoothly interpolate Directional SunLight in place (no cascade reset)
    final sky = PhysicalSkySource(
      sunDirection: shadowSunDir,
      turbidity: 6.8 + (3.2 - 6.8) * dayMix,
      rayleighCoefficient: 2.8 + (1.6 - 2.8) * dayMix,
      mieCoefficient: 0.0085 + (0.0045 - 0.0085) * dayMix,
      mieEccentricity: 0.88 + (0.80 - 0.88) * dayMix,
    );
    final existingSun = scene.sunLight;
    if (existingSun != null) {
      existingSun
        ..source = sky
        ..color = vm.Vector3(
          1.0,
          0.56 + (0.94 - 0.56) * dayMix,
          0.24 + (0.78 - 0.24) * dayMix,
        )
        ..intensity = 2.4 + (3.10 - 2.4) * dayMix
        ..shadowAmbientStrength = 0.22 + (0.42 - 0.22) * dayMix;
    }

    // Slightly lower exposure in daylight so colors read deeper and truer.
    // (Set only the exposure value: assigning a whole EnvironmentSettings would
    // reset the skybox, sky environment and sun light.)
    scene.exposure = 1.0 + (0.95 - 1.0) * dayMix;
    // Less flat sky fill in daylight so the sun's light and shadow read clearly.
    scene.environmentIntensity = 1.0 + (0.62 - 1.0) * dayMix;

    // 4. Time-sliced GPU re-bake of sky.fmat into scene IBL environment (smooth, zero snap!)
    scene.skyEnvironment?.invalidate();
    dashGroundEffects.updateAtmosphere(dayMix);
  }

  /// Opens or closes the Archipelago Explorer summary card.
  void showSummaryCard() {
    _phase = DemoPhase.ended;
    notifyListeners();
  }

  void resumeExploration() {
    _phase = DemoPhase.walking;
    notifyListeners();
  }

  /// Resets the playthrough back to Island 1 (Sallangan) spawn.
  void restartDemo() {
    player.resetToSpawn();
    final home = ambientLife.playerBoat;
    if (home != null && _activeVessel != home) _switchVessel(home);
    vinta?.resetToMooring();
    _phase = DemoPhase.walking;
    _canBoardVinta = false;
    _canDisembarkVinta = false;
    _currentIsla = IslandTerrain.islas.first;
    notifyListeners();
  }

  /// Active camera for the current `DemoPhase`.
  Camera buildActiveCamera() {
    if (_phase == DemoPhase.drone) {
      return drone.buildCamera();
    }
    if (_phase == DemoPhase.montage) {
      return montage.buildCamera();
    }
    if (_phase == DemoPhase.walking || vinta == null) {
      return player.buildCamera();
    }
    return vinta!.buildSailingCamera();
  }
}

/// World state remembered when the montage starts so it can be restored on exit.
class _MontageSaved {
  _MontageSaved({
    required this.playerX,
    required this.playerZ,
    required this.playerFacing,
    required this.vesselPos,
    required this.vesselHeading,
    required this.timeOfDay,
  });

  final double playerX;
  final double playerZ;
  final double playerFacing;
  final vm.Vector3 vesselPos;
  final double vesselHeading;
  final TimeOfDayMode timeOfDay;
}
