import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart' hide Material;
import 'package:flutter/services.dart';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import 'world/island_terrain.dart';
import 'world/island_world.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const OnceIslasApp());
}

class OnceIslasApp extends StatelessWidget {
  const OnceIslasApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Once Islas — Flutter 3D Game Open-World Explorer using Flutter Scene',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true),
      home: const OnceIslasDemoScreen(),
    );
  }
}

class OnceIslasDemoScreen extends StatefulWidget {
  const OnceIslasDemoScreen({super.key});

  @override
  State<OnceIslasDemoScreen> createState() => _OnceIslasDemoScreenState();
}

class _OnceIslasDemoScreenState extends State<OnceIslasDemoScreen> {
  final IslandWorld _world = IslandWorld();
  final FocusNode _focusNode = FocusNode();
  bool _showArchipelagoMap = false;
  bool _showControls = false;

  // Loading flow: the black vinta screen stays up for a minimum time, then
  // fades out over the already-running world.
  static const Duration _minSplash = kIsWeb
      ? Duration(milliseconds: 8000)
      : Duration(milliseconds: 2800);
  final Stopwatch _splashClock = Stopwatch()..start();
  bool _splashTimerStarted = false;
  bool _splashFading = false;
  bool _splashGone = false;
  double _blackOpacity = 0.0;
  bool _exitingMontage = false;

  @override
  void initState() {
    super.initState();
    _world.addListener(_onWorldChanged);
    _world.initialize();
  }

  @override
  void dispose() {
    _world.removeListener(_onWorldChanged);
    _world.scene.dispose();
    _world.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  /// Fades to black, leaves the montage, then fades back in.
  Future<void> _exitMontageWithFade() async {
    if (_exitingMontage) return;
    _exitingMontage = true;
    setState(() => _blackOpacity = 1.0);
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (!mounted) return;
    if (_world.phase == DemoPhase.montage) _world.toggleMontageMode();
    setState(() => _blackOpacity = 0.0);
    await Future<void>.delayed(const Duration(milliseconds: 600));
    _exitingMontage = false;
  }

  void _onWorldChanged() {
    if (!mounted) return;
    if (_world.isReady && !_splashTimerStarted) {
      _splashTimerStarted = true;
      final remaining = _minSplash - _splashClock.elapsed;
      Future<void>.delayed(
        remaining.isNegative ? Duration.zero : remaining,
        () {
          if (mounted) setState(() => _splashFading = true);
        },
      );
    }
    setState(() {});
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (_showControls) {
      if (event is KeyDownEvent &&
          (event.logicalKey == LogicalKeyboardKey.keyH ||
              event.logicalKey == LogicalKeyboardKey.escape)) {
        setState(() => _showControls = false);
      }
      return KeyEventResult.handled;
    }
    if (_world.phase == DemoPhase.montage) {
      // During the cinematic montage every key is disabled except Esc (exit).
      if (event is KeyDownEvent &&
          event.logicalKey == LogicalKeyboardKey.escape) {
        _exitMontageWithFade();
      }
      return KeyEventResult.handled;
    }
    if (event is KeyDownEvent) {
      if (event.logicalKey == LogicalKeyboardKey.keyH) {
        setState(() {
          _showControls = true;
          _showArchipelagoMap = false;
        });
        return KeyEventResult.handled;
      }
      if (_world.phase == DemoPhase.drone &&
          (event.logicalKey == LogicalKeyboardKey.keyM ||
              event.logicalKey == LogicalKeyboardKey.keyE ||
              event.logicalKey == LogicalKeyboardKey.keyT ||
              event.logicalKey == LogicalKeyboardKey.keyL ||
              event.logicalKey == LogicalKeyboardKey.keyK ||
              event.logicalKey == LogicalKeyboardKey.keyU)) {
        // Drone mode only responds to drone controls.
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.keyM) {
        setState(() => _showArchipelagoMap = !_showArchipelagoMap);
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.escape &&
          _showArchipelagoMap) {
        setState(() => _showArchipelagoMap = false);
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.keyE && !_showArchipelagoMap) {
        _world.triggerInteract();
        return KeyEventResult.handled;
      }
      if ((event.logicalKey == LogicalKeyboardKey.keyT ||
              event.logicalKey == LogicalKeyboardKey.keyL) &&
          !_showArchipelagoMap) {
        _world.toggleTimeOfDay();
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.keyV && !_showArchipelagoMap) {
        _world.toggleDroneMode();
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.keyK && !_showArchipelagoMap) {
        _world.toggleMontageMode();
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.keyU && !_showArchipelagoMap) {
        _world.toggleAudioMute();
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.escape &&
          !_showArchipelagoMap &&
          (_world.isDroneActive || _world.isMontageActive)) {
        if (_world.isDroneActive) {
          _world.toggleDroneMode();
        } else {
          _world.toggleMontageMode();
        }
        return KeyEventResult.handled;
      }
    }
    if (_showArchipelagoMap) {
      return KeyEventResult.ignored;
    }
    if (_world.phase == DemoPhase.drone) {
      if (event is KeyDownEvent) {
        if (event.logicalKey == LogicalKeyboardKey.keyP) {
          _world.toggleDroneFlightMode();
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.bracketRight ||
            event.logicalKey == LogicalKeyboardKey.period) {
          _world.droneSkipToNextIsla();
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.bracketLeft ||
            event.logicalKey == LogicalKeyboardKey.comma) {
          _world.droneSkipToPreviousIsla();
          return KeyEventResult.handled;
        }
      }
      return _world.drone.handleKeyEvent(event)
          ? KeyEventResult.handled
          : KeyEventResult.ignored;
    }
    if (_world.phase == DemoPhase.walking) {
      return _world.player.handleKeyEvent(event)
          ? KeyEventResult.handled
          : KeyEventResult.ignored;
    } else if (_world.phase == DemoPhase.sailing) {
      return (_world.vinta?.handleKeyEvent(event) ?? false)
          ? KeyEventResult.handled
          : KeyEventResult.ignored;
    }
    return KeyEventResult.ignored;
  }

  void _handlePointerMove(Offset delta) {
    if (_showArchipelagoMap) return;
    if (_world.phase == DemoPhase.drone) {
      _world.drone.look(delta);
    } else if (_world.phase == DemoPhase.walking) {
      _world.player.look(delta);
    } else if (_world.phase == DemoPhase.sailing) {
      _world.vinta?.look(delta);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF062538),
      body: Focus(
        focusNode: _focusNode,
        autofocus: true,
        onKeyEvent: _handleKeyEvent,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _focusNode.requestFocus(),
          onPanUpdate: (details) => _handlePointerMove(details.delta),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // 3D Viewport
              if (_world.isReady)
                SceneView(
                  _world.scene,
                  warmUp: true,
                  onTick: _world.tick,
                  cameraBuilder: (_) => _world.buildActiveCamera(),
                ),

              // Minimal Camera-POV Optical Lens Flare when facing the setting sun
              if (_world.isReady && !_showArchipelagoMap)
                Positioned.fill(
                  child: IgnorePointer(
                    child: _MinimalSunLensFlareOverlay(world: _world),
                  ),
                ),

              // Realistic Quadcopter Drone Simulation HUD (Viewfinder brackets, Artificial Horizon,
              // Pitch Ladder, Compass Tape, Altitude/Vertical-Speed Tape, REC, Battery & GPS)
              if (_world.isReady &&
                  _world.phase == DemoPhase.drone &&
                  !_showArchipelagoMap)
                Positioned.fill(
                  child: IgnorePointer(
                    child: _DroneSimulationHudOverlay(world: _world),
                  ),
                ),

              // Separate Cinematic Montage Widescreen Letterbox & Shot Director Overlay
              if (_world.isReady &&
                  _world.phase == DemoPhase.montage &&
                  !_showArchipelagoMap)
                Positioned.fill(child: _CinematicMontageOverlay(world: _world)),

              // Top-right Live Archipelago Radar Minimap (hidden in drone and montage views)
              if (_world.isReady &&
                  _world.phase != DemoPhase.montage &&
                  _world.phase != DemoPhase.drone)
                Positioned(
                  top: 20,
                  right: 20,
                  child: _ArchipelagoMinimapCard(
                    world: _world,
                    onTapMap: () => setState(() => _showArchipelagoMap = true),
                  ),
                ),

              // Bottom-right: "Press Esc to exit" while in the drone view
              if (_world.isReady && _world.phase == DemoPhase.drone)
                const Positioned(
                  bottom: 16,
                  right: 16,
                  child: IgnorePointer(child: _EscExitHint()),
                ),

              // Bottom-right: help button
              if (_world.isReady &&
                  _world.phase != DemoPhase.montage &&
                  _world.phase != DemoPhase.drone &&
                  !_showArchipelagoMap)
                Positioned(
                  bottom: 16,
                  right: 16,
                  child: _HelpButton(
                    onTap: () => setState(() => _showControls = true),
                  ),
                ),

              // Top-center discovery toast
              if (_world.isReady &&
                  _world.discoveryBannerText != null &&
                  _world.phase != DemoPhase.montage)
                Positioned(
                  top: 20,
                  left: 260,
                  right: 250,
                  child: IgnorePointer(
                    child: Center(
                      child: _DiscoveryToastBanner(
                        text: _world.discoveryBannerText!,
                      ),
                    ),
                  ),
                ),

              // Center reticle while walking or sailing (Drone Cam draws its own crosshair)
              if (_world.isReady &&
                  (_world.phase == DemoPhase.walking ||
                      _world.phase == DemoPhase.sailing) &&
                  !_showArchipelagoMap)
                const IgnorePointer(child: Center(child: _CenterReticle())),

              // Contextual Boarding OR Disembarking prompt ("Press E")
              if (_world.isReady &&
                  !_showArchipelagoMap &&
                  ((_world.phase == DemoPhase.walking &&
                          _world.canBoardVinta) ||
                      (_world.phase == DemoPhase.sailing &&
                          (_world.canDisembarkVinta ||
                              _world.canSwitchVessel))))
                Positioned(
                  bottom: 64,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: _InteractPromptPill(
                      isBoarding: _world.phase == DemoPhase.walking,
                      isSwitching:
                          _world.phase == DemoPhase.sailing &&
                          _world.canSwitchVessel,
                      islaName: _world.currentIsla.name,
                      onPressed: _world.triggerInteract,
                    ),
                  ),
                ),

              // Bottom-left title
              if (_world.isReady &&
                  _world.phase != DemoPhase.montage &&
                  !_showArchipelagoMap)
                const Positioned(
                  bottom: 16,
                  left: 16,
                  child: IgnorePointer(child: _BottomTitle()),
                ),

              // Controls help panel
              if (_world.isReady && _showControls)
                Positioned.fill(
                  child: _ControlsHelpPanel(
                    onClose: () => setState(() => _showControls = false),
                  ),
                ),

              // Full-screen interactive "#LetsGOna Once Islas Zamboanga City" Archipelago Map
              if (_world.isReady && _showArchipelagoMap)
                Positioned.fill(
                  child: _OnceIslasMapModal(
                    world: _world,
                    onClose: () => setState(() => _showArchipelagoMap = false),
                  ),
                ),

              // Fade-to-black curtain (used when leaving the montage)
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    opacity: _blackOpacity,
                    duration: Duration(
                      milliseconds: _blackOpacity > 0.5 ? 650 : 550,
                    ),
                    curve: Curves.easeInOut,
                    child: const ColoredBox(color: Colors.black),
                  ),
                ),
              ),

              // Black loading screen with the vinta; fades away once the world is up
              if (!_splashGone)
                Positioned.fill(
                  child: IgnorePointer(
                    ignoring: _splashFading,
                    child: AnimatedOpacity(
                      opacity: _splashFading ? 0.0 : 1.0,
                      duration: const Duration(milliseconds: 900),
                      curve: Curves.easeInOut,
                      onEnd: () {
                        if (_splashFading && mounted) {
                          setState(() => _splashGone = true);
                        }
                      },
                      child: const _LoadingSplash(),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoadingSplash extends StatefulWidget {
  const _LoadingSplash();

  @override
  State<_LoadingSplash> createState() => _LoadingSplashState();
}

/// Black loading screen: a small, slowly orbiting 3D view of the real vinta
/// model (`assets/models/vinta.glb`) with a "Loading" line underneath.
class _LoadingSplashState extends State<_LoadingSplash>
    with SingleTickerProviderStateMixin {
  final Scene _scene = Scene();
  late final AnimationController _dots = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat();

  Node? _boat;
  double _time = 0.0;

  @override
  void initState() {
    super.initState();
    _loadBoat();
  }

  Future<void> _loadBoat() async {
    try {
      Node boat;
      try {
        boat = await loadScene('assets/models/vinta.glb');
      } catch (_) {
        boat = await Node.fromGlbAsset('assets/models/vinta.glb');
      }
      if (!mounted) return;
      _brighten(boat);
      _scene.sunLight = SunLight(
        PhysicalSkySource(
          sunDirection: vm.Vector3(-0.35, 0.75, 0.55).normalized(),
          turbidity: 3.2,
          rayleighCoefficient: 1.6,
          mieCoefficient: 0.0045,
          mieEccentricity: 0.80,
        ),
        color: vm.Vector3(1.0, 0.95, 0.85),
        intensity: 2.8,
        castsShadow: false,
      );
      _scene.add(boat);
      setState(() => _boat = boat);
    } catch (e) {
      debugPrint('Loading screen vinta failed to load: $e');
    }
  }

  /// Gives the model a little self-lit fill so it reads well on black.
  void _brighten(Node node) {
    final mesh = node.mesh;
    if (mesh != null) {
      for (final prim in mesh.primitives) {
        final m = prim.material;
        if (m is PhysicallyBasedMaterial && m.emissiveTexture == null) {
          final c = m.baseColorFactor;
          // Textured parts (the sail) keep their own colours; plain parts get fill.
          final fill = m.baseColorTexture != null ? 0.0 : 0.4;
          m.emissiveFactor = vm.Vector4(
            c.x * fill,
            c.y * fill,
            c.z * fill,
            1.0,
          );
        }
      }
    }
    for (final child in node.children) {
      _brighten(child);
    }
  }

  void _onTick(Duration elapsed, double dt) {
    _time = elapsed.inMicroseconds / 1e6;
    _boat
      ?..position = vm.Vector3(0.0, math.sin(_time * 1.6) * 0.08, 0.0)
      ..rotation = vm.Quaternion.axisAngle(
        vm.Vector3(0.0, 0.0, 1.0),
        math.sin(_time * 1.3) * 0.03,
      );
  }

  PerspectiveCamera _camera() {
    // Slow, cinematic swing around the boat
    final theta = 0.65 + 0.35 * math.sin(_time * 0.35);
    const dist = 13.0;
    const elevation = 0.2;
    final target = vm.Vector3(0.0, 2.1, 0.0);
    final position =
        target +
        vm.Vector3(
          math.sin(theta) * math.cos(elevation) * dist,
          math.sin(elevation) * dist,
          math.cos(theta) * math.cos(elevation) * dist,
        );
    return PerspectiveCamera(
      position: position,
      target: target,
      fovRadiansY: 32.0 * math.pi / 180.0,
    );
  }

  @override
  void dispose() {
    _dots.dispose();
    _scene.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 340,
              height: 240,
              child: _boat == null
                  ? const SizedBox.shrink()
                  : SceneView(
                      _scene,
                      warmUp: true,
                      onTick: _onTick,
                      cameraBuilder: (_) => _camera(),
                    ),
            ),
            const SizedBox(height: 14),
            AnimatedBuilder(
              animation: _dots,
              builder: (context, _) {
                final n = (_dots.value * 4).floor() % 4;
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Loading Once Islas',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 15,
                        letterSpacing: 1.2,
                      ),
                    ),
                    SizedBox(
                      width: 22,
                      child: Text(
                        '.' * n,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 15,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _DiscoveryToastBanner extends StatelessWidget {
  const _DiscoveryToastBanner({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      decoration: BoxDecoration(
        color: _hudPanel,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.auto_awesome, color: Color(0xFFFFD166), size: 18),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              text,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ArchipelagoMinimapCard extends StatelessWidget {
  const _ArchipelagoMinimapCard({required this.world, required this.onTapMap});

  final IslandWorld world;
  final VoidCallback onTapMap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTapMap,
      child: Container(
        width: 196,
        height: 214,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xD9051A28),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0x6638E8D4)),
          boxShadow: const [
            BoxShadow(
              color: Colors.black54,
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'ONCE ISLAS RADAR',
                  style: TextStyle(
                    color: Color(0xFF38E8D4),
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.9,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white10,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    'Click / M',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 9,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: CustomPaint(
                  size: Size.infinite,
                  painter: _ArchipelagoMapPainter(
                    world: world,
                    showLabels: false,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Nearest: #${world.currentIsla.id} ${world.currentIsla.name}',
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ArchipelagoMapPainter extends CustomPainter {
  _ArchipelagoMapPainter({
    required this.world,
    required this.showLabels,
    this.selectedIslaId,
  });

  final IslandWorld world;
  final bool showLabels;
  final int? selectedIslaId;

  static const double minX = -435.0;
  static const double maxX = 545.0;
  static const double minZ = -555.0;
  static const double maxZ = 105.0;

  static Offset worldToCanvas(double x, double z, Size size) {
    final u = ((x - minX) / (maxX - minX)).clamp(0.0, 1.0);
    final v = ((z - minZ) / (maxZ - minZ)).clamp(0.0, 1.0);
    return Offset(u * size.width, v * size.height);
  }

  @override
  void paint(Canvas canvas, Size size) {
    // Deep Moro Gulf background gradient
    final bgRect = Offset.zero & size;
    final bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF073A59), Color(0xFF052338)],
      ).createShader(bgRect);
    canvas.drawRect(bgRect, bgPaint);

    // Subtle navigation grid lines
    final gridPaint = Paint()
      ..color = const Color(0x1838E8D4)
      ..strokeWidth = 1.0;
    for (var i = 1; i < 4; i++) {
      final gx = size.width * (i / 4);
      final gy = size.height * (i / 4);
      canvas.drawLine(Offset(gx, 0), Offset(gx, size.height), gridPaint);
      canvas.drawLine(Offset(0, gy), Offset(size.width, gy), gridPaint);
    }

    final scaleX = size.width / (maxX - minX);
    final scaleZ = size.height / (maxZ - minZ);
    final avgScale = (scaleX + scaleZ) * 0.5;

    final lagoonPaint = Paint()..color = const Color(0x4438E8D4);
    final sandbarPaint = Paint()..color = const Color(0xCCF3E4C2);

    // Draw all 11 islands with their shallow turquoise reef halos & sandbar crescents
    for (final isla in IslandTerrain.islas) {
      final center = worldToCanvas(isla.centerX, isla.centerZ, size);
      final rx = math.max(4.0, isla.radiusX * scaleX);
      final rz = math.max(4.0, isla.radiusZ * scaleZ);

      // Turquoise reef halo
      canvas.drawOval(
        Rect.fromCenter(center: center, width: rx * 2.8, height: rz * 2.8),
        lagoonPaint,
      );

      // Landing / sandbar beach crescent indicator
      final landing = worldToCanvas(isla.landingX, isla.landingZ, size);
      canvas.drawCircle(landing, math.max(3.5, avgScale * 12.0), sandbarPaint);

      // Island body color (rocky ochre-slate vs lush emerald canopy)
      final isDiscovered = world.discoveredIslaIds.contains(isla.id);
      final isCurrent = world.currentIsla.id == isla.id;
      final isSelected = selectedIslaId == isla.id;

      final bodyColor = Color.lerp(
        const Color(0xFF3B9B48),
        const Color(0xFF8C6239),
        isla.rockiness * 0.65,
      )!;

      final islandPaint = Paint()
        ..color = isDiscovered ? bodyColor : bodyColor.withValues(alpha: 0.72);
      canvas.drawOval(
        Rect.fromCenter(center: center, width: rx * 1.9, height: rz * 1.9),
        islandPaint,
      );

      if (isCurrent || isSelected) {
        final ringPaint = Paint()
          ..color = isSelected
              ? const Color(0xFFFFD166)
              : const Color(0xFF38E8D4)
          ..style = PaintingStyle.stroke
          ..strokeWidth = showLabels ? 2.2 : 1.5;
        canvas.drawOval(
          Rect.fromCenter(
            center: center,
            width: rx * 2.5 + 4,
            height: rz * 2.5 + 4,
          ),
          ringPaint,
        );
      }

      if (showLabels) {
        final tp = TextPainter(
          text: TextSpan(
            text: '${isla.id}. ${isla.name.toUpperCase()}',
            style: TextStyle(
              color: isSelected ? const Color(0xFFFFD166) : Colors.white,
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              shadows: const [Shadow(color: Colors.black, blurRadius: 4)],
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(
          canvas,
          Offset(center.dx - tp.width * 0.5, center.dy - rz - 15),
        );
      }
    }

    // Draw Ambient Sailing Vinta Fleet markers
    final fleetPaint = Paint()..color = const Color(0xCCFFD166);
    for (final av in world.ambientLife.vintaPositions) {
      final avCanvas = worldToCanvas(av.x, av.y, size);
      canvas.drawCircle(avCanvas, showLabels ? 3.8 : 2.5, fleetPaint);
    }

    // Draw Player Vinta marker
    if (world.vinta != null) {
      final vp = world.vinta!.position;
      final vCanvas = worldToCanvas(vp.x, vp.z, size);
      final vintaPaint = Paint()..color = const Color(0xFFFF9F1C);
      canvas.drawCircle(vCanvas, showLabels ? 5.5 : 3.8, vintaPaint);
    }

    // Draw Dash Player marker + heading arrow
    final pXZ = world.activeWorldXZ;
    final pCanvas = worldToCanvas(pXZ.x, pXZ.y, size);
    final heading = world.activeHeadingRadians;
    final dir = Offset(math.sin(heading), math.cos(heading));

    final conePaint = Paint()
      ..color = const Color(0x5538E8D4)
      ..style = PaintingStyle.fill;
    final coneLen = showLabels ? 22.0 : 14.0;
    final perp = Offset(-dir.dy, dir.dx);
    final conePath = Path()
      ..moveTo(pCanvas.dx, pCanvas.dy)
      ..lineTo(
        pCanvas.dx + dir.dx * coneLen + perp.dx * (coneLen * 0.45),
        pCanvas.dy + dir.dy * coneLen + perp.dy * (coneLen * 0.45),
      )
      ..lineTo(
        pCanvas.dx + dir.dx * coneLen - perp.dx * (coneLen * 0.45),
        pCanvas.dy + dir.dy * coneLen - perp.dy * (coneLen * 0.45),
      )
      ..close();
    canvas.drawPath(conePath, conePaint);

    canvas.drawCircle(
      pCanvas,
      showLabels ? 6.0 : 4.2,
      Paint()..color = Colors.white,
    );
    canvas.drawCircle(
      pCanvas,
      showLabels ? 4.0 : 2.8,
      Paint()..color = const Color(0xFF00B4D8),
    );
  }

  @override
  bool shouldRepaint(covariant _ArchipelagoMapPainter oldDelegate) => true;
}

class _CenterReticle extends StatelessWidget {
  const _CenterReticle();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 6,
      height: 6,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.75),
        shape: BoxShape.circle,
        boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 4)],
      ),
    );
  }
}

/// Renders a clean, minimal optical lens flare (4 delicate aperture ghosts away
/// from the sun disk, leaving the setting sun completely unobstructed) when the
/// active 3rd-person camera faces toward the sunset horizon.
class _MinimalSunLensFlareOverlay extends StatelessWidget {
  const _MinimalSunLensFlareOverlay({required this.world});

  final IslandWorld world;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.infinite,
      painter: _MinimalSunLensFlarePainter(world: world),
    );
  }
}

class _MinimalSunLensFlarePainter extends CustomPainter {
  _MinimalSunLensFlarePainter({required this.world});

  final IslandWorld world;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final camera = world.buildActiveCamera();
    final sunDir = world.activeSunDirection;
    final sunDot = camera.forward.dot(sunDir);
    if (sunDot <= 0.30) return;

    final sunWorldPos = camera.position + sunDir * 800.0;
    final sunUv = camera.projectToScreenUv(sunWorldPos, size);
    if (sunUv == null) return;

    final offscreenDist = math.max(
      (sunUv.x - 0.5).abs() - 0.52,
      (sunUv.y - 0.5).abs() - 0.52,
    );
    if (offscreenDist > 0.25) return;
    final edgeFade = 1.0 - (offscreenDist.clamp(0.0, 0.25) / 0.25);
    final strength =
        math.pow(((sunDot - 0.30) / 0.70).clamp(0.0, 1.0), 1.6).toDouble() *
        edgeFade;
    if (strength <= 0.01) return;

    final sunScreen = Offset(sunUv.x * size.width, sunUv.y * size.height);
    final screenCenter = Offset(size.width * 0.5, size.height * 0.5);
    final flareAxis = screenCenter - sunScreen;
    final dayMix = world.daylightMix;

    // Subtle warm golden summer sun bloom aura around the daylight sun (no stiff triangle spokes)
    if (dayMix > 0.01) {
      final auraAlpha = (0.16 * dayMix * strength).clamp(0.0, 1.0);
      final auraPaint = Paint()
        ..blendMode = BlendMode.plus
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFFFD166).withValues(alpha: auraAlpha),
            const Color(0xFFFF9F1C).withValues(alpha: auraAlpha * 0.35),
            Colors.transparent,
          ],
          stops: const [0.0, 0.45, 1.0],
        ).createShader(Rect.fromCircle(center: sunScreen, radius: 135.0));
      canvas.drawCircle(sunScreen, 135.0, auraPaint);
    }

    // 4 minimal, delicate optical aperture ghosts placed away from the sun disk
    // (t >= 0.45) so the setting sun itself stays 100% crisp and uncovered
    const ghosts =
        <({double t, double radius, Color color, double alpha, bool ringOnly})>[
          (
            t: 0.48,
            radius: 20.0,
            color: Color(0xFFFFC86B),
            alpha: 0.11,
            ringOnly: true,
          ),
          (
            t: 0.84,
            radius: 13.0,
            color: Color(0xFFFF9A4D),
            alpha: 0.13,
            ringOnly: false,
          ),
          // Tiny green-gold internal coated-lens reflection dot (as in reference photo 1)
          (
            t: 1.18,
            radius: 6.5,
            color: Color(0xFFA8F070),
            alpha: 0.28,
            ringOnly: false,
          ),
          (
            t: 1.54,
            radius: 28.0,
            color: Color(0xFFE06D94),
            alpha: 0.09,
            ringOnly: true,
          ),
        ];

    for (final g in ghosts) {
      final center = sunScreen + flareAxis * g.t;
      final a = (g.alpha * strength).clamp(0.0, 1.0);
      if (g.ringOnly) {
        final ringPaint = Paint()
          ..blendMode = BlendMode.plus
          ..color = g.color.withValues(alpha: a)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6;
        canvas.drawCircle(center, g.radius, ringPaint);
      } else {
        final ghostPaint = Paint()
          ..blendMode = BlendMode.plus
          ..shader = RadialGradient(
            colors: [
              g.color.withValues(alpha: a),
              g.color.withValues(alpha: a * 0.4),
              Colors.transparent,
            ],
            stops: const [0.0, 0.65, 1.0],
          ).createShader(Rect.fromCircle(center: center, radius: g.radius));
        canvas.drawCircle(center, g.radius, ghostPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MinimalSunLensFlarePainter oldDelegate) => true;
}

class _InteractPromptPill extends StatelessWidget {
  const _InteractPromptPill({
    required this.isBoarding,
    required this.isSwitching,
    required this.islaName,
    required this.onPressed,
  });

  final bool isBoarding;
  final bool isSwitching;
  final String islaName;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final label = isSwitching
        ? 'Press E  —  Hop onto the nearby vinta'
        : isBoarding
        ? 'Press E  —  Board vinta'
        : 'Press E  —  Anchor & explore $islaName on foot';
    final icon = (isBoarding || isSwitching) ? Icons.sailing : Icons.hiking;

    return GestureDetector(
      onTap: onPressed,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xE608293E),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: const Color(0xFF38E8D4), width: 1.5),
          boxShadow: const [
            BoxShadow(
              color: Color(0x6638E8D4),
              blurRadius: 16,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: const Color(0xFF38E8D4), size: 20),
            const SizedBox(width: 10),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OnceIslasMapModal extends StatefulWidget {
  const _OnceIslasMapModal({required this.world, required this.onClose});

  final IslandWorld world;
  final VoidCallback onClose;

  @override
  State<_OnceIslasMapModal> createState() => _OnceIslasMapModalState();
}

class _OnceIslasMapModalState extends State<_OnceIslasMapModal> {
  late OnceIslaInfo _selectedIsla;

  @override
  void initState() {
    super.initState();
    _selectedIsla = widget.world.currentIsla;
  }

  void _handleCanvasTap(Offset localPos, Size canvasSize) {
    OnceIslaInfo? tapped;
    var bestDist = 36.0;
    for (final isla in IslandTerrain.islas) {
      final pt = _ArchipelagoMapPainter.worldToCanvas(
        isla.centerX,
        isla.centerZ,
        canvasSize,
      );
      final d = (pt - localPos).distance;
      if (d < bestDist) {
        bestDist = d;
        tapped = isla;
      }
    }
    if (tapped != null) {
      setState(() => _selectedIsla = tapped!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final world = widget.world;

    return Container(
      color: Colors.black.withValues(alpha: 0.72),
      padding: const EdgeInsets.all(28),
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 1020, maxHeight: 680),
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: const Color(0xF5061E2E),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: const Color(0x8838E8D4), width: 1.5),
            boxShadow: const [BoxShadow(color: Colors.black87, blurRadius: 28)],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                children: [
                  const Icon(
                    Icons.map_rounded,
                    color: Color(0xFF38E8D4),
                    size: 26,
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Once Islas Archipelago Map',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                          ),
                        ),
                        Text(
                          '11 Islands & Islets across Barangays Panubigan & Dita • Click any island to inspect or fast-travel',
                          style: TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0x2638E8D4),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0x6638E8D4)),
                    ),
                    child: Text(
                      'Explored: ${world.discoveredIslaIds.length} / 11 Islas',
                      style: const TextStyle(
                        color: Color(0xFF38E8D4),
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  IconButton(
                    onPressed: widget.onClose,
                    icon: const Icon(Icons.close, color: Colors.white70),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Body: Interactive Archipelago Chart + 11-Island Directory & Fast-Travel Panel
              Expanded(
                child: Row(
                  children: [
                    // Left: Interactive 2D Archipelago Chart
                    Expanded(
                      flex: 6,
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final chartSize = Size(
                            constraints.maxWidth,
                            constraints.maxHeight,
                          );
                          return GestureDetector(
                            onTapDown: (d) =>
                                _handleCanvasTap(d.localPosition, chartSize),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: Stack(
                                children: [
                                  CustomPaint(
                                    size: chartSize,
                                    painter: _ArchipelagoMapPainter(
                                      world: world,
                                      showLabels: true,
                                      selectedIslaId: _selectedIsla.id,
                                    ),
                                  ),
                                  Positioned(
                                    bottom: 10,
                                    left: 12,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.black54,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: const Text(
                                        'Blue Dot: Dash  •  Orange Dot: Vinta  •  Cream Rings: Crescent Sandbars',
                                        style: TextStyle(
                                          color: Colors.white70,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 18),

                    // Right: Selected Island Details + 11-Island List
                    Expanded(
                      flex: 5,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Selected Island Card
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0A2E44),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: const Color(0xFFFFD166),
                                width: 1.2,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      'ISLA #${_selectedIsla.id}: ${_selectedIsla.name.toUpperCase()}',
                                      style: const TextStyle(
                                        color: Color(0xFFFFD166),
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const Spacer(),
                                    Text(
                                      'Peak +${_selectedIsla.peakHeight.toStringAsFixed(1)}m',
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _selectedIsla.subtitle,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  _selectedIsla.rockiness > 0.65
                                      ? 'Formation: Wave-cut ochre/karst rock terraces, sea stacks & steep coastal cliffs'
                                      : 'Formation: Powdery coral-white crescent sandbar spit & turquoise reef lagoon',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11.5,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Expanded(
                                      child: ElevatedButton.icon(
                                        onPressed: () {
                                          world.fastTravelToIsla(
                                            _selectedIsla,
                                            arriveByVinta: false,
                                          );
                                          widget.onClose();
                                        },
                                        icon: const Icon(
                                          Icons.hiking,
                                          size: 16,
                                        ),
                                        label: const Text('Land on Foot'),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: const Color(
                                            0xFF38E8D4,
                                          ),
                                          foregroundColor: const Color(
                                            0xFF041D2D,
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 10,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        onPressed: () {
                                          world.fastTravelToIsla(
                                            _selectedIsla,
                                            arriveByVinta: true,
                                          );
                                          widget.onClose();
                                        },
                                        icon: const Icon(
                                          Icons.sailing,
                                          size: 16,
                                        ),
                                        label: const Text('Sail Lagoon'),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: const Color(
                                            0xFF38E8D4,
                                          ),
                                          side: const BorderSide(
                                            color: Color(0xFF38E8D4),
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 10,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        onPressed: () {
                                          world.droneFlyToIsla(_selectedIsla);
                                          widget.onClose();
                                        },
                                        icon: const Icon(
                                          Icons.flight_takeoff_rounded,
                                          size: 16,
                                        ),
                                        label: const Text('Drone Tour'),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: const Color(
                                            0xFFFFD166,
                                          ),
                                          side: const BorderSide(
                                            color: Color(0xFFFFD166),
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 10,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),

                          // Scrollable 11-Island Directory
                          Expanded(
                            child: ListView.separated(
                              itemCount: IslandTerrain.islas.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 6),
                              itemBuilder: (context, index) {
                                final isla = IslandTerrain.islas[index];
                                final isSelected = isla.id == _selectedIsla.id;
                                final isDiscovered = world.discoveredIslaIds
                                    .contains(isla.id);

                                return InkWell(
                                  onTap: () =>
                                      setState(() => _selectedIsla = isla),
                                  borderRadius: BorderRadius.circular(10),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? const Color(0x3338E8D4)
                                          : Colors.white.withValues(
                                              alpha: 0.05,
                                            ),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: isSelected
                                            ? const Color(0xFF38E8D4)
                                            : Colors.white12,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          isDiscovered
                                              ? Icons.check_circle
                                              : Icons.radio_button_unchecked,
                                          size: 16,
                                          color: isDiscovered
                                              ? const Color(0xFF38E8D4)
                                              : Colors.white38,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '${isla.id}. ${isla.name}',
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              Text(
                                                isla.subtitle,
                                                style: const TextStyle(
                                                  color: Colors.white60,
                                                  fontSize: 11,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        TextButton(
                                          onPressed: () {
                                            world.fastTravelToIsla(isla);
                                            widget.onClose();
                                          },
                                          child: const Text(
                                            'Go →',
                                            style: TextStyle(
                                              color: Color(0xFFFFD166),
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Realistic DJI / Quadcopter UAV Flight & Gimbal Telemetry HUD Overlay
/// displayed whenever the Aerial Drone Camera (`DemoPhase.drone`) is active.
class _DroneSimulationHudOverlay extends StatelessWidget {
  const _DroneSimulationHudOverlay({required this.world});

  final IslandWorld world;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.infinite,
      painter: _DroneSimulationHudPainter(world: world),
    );
  }
}

class _DroneSimulationHudPainter extends CustomPainter {
  _DroneSimulationHudPainter({required this.world});

  final IslandWorld world;

  void _drawText(
    Canvas canvas,
    String text,
    Offset pos, {
    Color color = const Color(0xDD38E8D4),
    double fontSize = 11.0,
    FontWeight fontWeight = FontWeight.w700,
    bool center = false,
    bool alignRight = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: fontWeight,
          letterSpacing: 0.7,
          shadows: const [Shadow(color: Colors.black87, blurRadius: 4)],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    var dx = pos.dx;
    if (center) {
      dx -= tp.width * 0.5;
    } else if (alignRight) {
      dx -= tp.width;
    }
    tp.paint(canvas, Offset(dx, pos.dy));
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 100 || size.height <= 100) return;

    final drone = world.drone;
    final pos = drone.position;
    final alt = drone.altitudeMeters;
    final spd = drone.speedMetersPerSecond;
    final pitchDeg = drone.pitchDegrees;
    final rollDeg = drone.bankRollDegrees;
    final compassDeg = drone.compassDegrees;
    final isla = world.currentIsla;
    final t = world.elapsedSeconds;

    const hudCyan = Color(0xCC38E8D4);
    const hudCyanFaint = Color(0x4438E8D4);
    const hudGold = Color(0xDDFFD166);

    final linePaint = Paint()
      ..color = hudCyan
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;

    final faintPaint = Paint()
      ..color = hudCyanFaint
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    // 1. Viewfinder Framing Corner Brackets + Subtle Rule-of-Thirds Grid
    final frameRect = Rect.fromLTWH(
      44.0,
      118.0,
      size.width - 88.0,
      size.height - 216.0,
    );
    const cornerLen = 28.0;

    // Rule of thirds subtle lines
    for (var i = 1; i <= 2; i++) {
      final vx = frameRect.left + frameRect.width * (i / 3.0);
      final hy = frameRect.top + frameRect.height * (i / 3.0);
      canvas.drawLine(
        Offset(vx, frameRect.top + 14),
        Offset(vx, frameRect.bottom - 14),
        faintPaint,
      );
      canvas.drawLine(
        Offset(frameRect.left + 14, hy),
        Offset(frameRect.right - 14, hy),
        faintPaint,
      );
    }

    // 4 Corner L-brackets
    void drawCorner(double x, double y, double sx, double sy) {
      final p = Path()
        ..moveTo(x, y + sy * cornerLen)
        ..lineTo(x, y)
        ..lineTo(x + sx * cornerLen, y);
      canvas.drawPath(p, linePaint..strokeWidth = 2.0);
    }

    drawCorner(frameRect.left, frameRect.top, 1, 1);
    drawCorner(frameRect.right, frameRect.top, -1, 1);
    drawCorner(frameRect.left, frameRect.bottom, 1, -1);
    drawCorner(frameRect.right, frameRect.bottom, -1, -1);

    // 2. Top-Center Heading Compass Tape (N / NE / E / SE / S / SW / W / NW)
    final cx = size.width * 0.5;
    final cy = size.height * 0.5;
    final compassY = frameRect.top - 22.0;
    const tapeHalfW = 165.0;

    final tapeBgPaint = Paint()
      ..color = const Color(0x88041622)
      ..style = PaintingStyle.fill;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(cx, compassY),
          width: tapeHalfW * 2 + 24,
          height: 30,
        ),
        const Radius.circular(8),
      ),
      tapeBgPaint,
    );

    canvas.save();
    canvas.clipRect(
      Rect.fromCenter(
        center: Offset(cx, compassY),
        width: tapeHalfW * 2,
        height: 30,
      ),
    );

    const degPerPixel = 0.42;
    final startDeg = (compassDeg - tapeHalfW * degPerPixel).floor();
    final endDeg = (compassDeg + tapeHalfW * degPerPixel).ceil();
    for (var d = startDeg; d <= endDeg; d++) {
      if (d % 15 != 0) continue;
      final normD = ((d % 360) + 360) % 360;
      final offsetPx = (d - compassDeg) / degPerPixel;
      final tx = cx + offsetPx;
      final isCardinal = (normD % 45 == 0);
      canvas.drawLine(
        Offset(tx, compassY + (isCardinal ? 4 : 8)),
        Offset(tx, compassY + 13),
        linePaint..strokeWidth = isCardinal ? 1.6 : 1.0,
      );
      if (isCardinal) {
        final label = switch (normD) {
          0 => 'N',
          45 => 'NE',
          90 => 'E',
          135 => 'SE',
          180 => 'S',
          225 => 'SW',
          270 => 'W',
          315 => 'NW',
          _ => '$normD°',
        };
        _drawText(
          canvas,
          label,
          Offset(tx, compassY - 12),
          color: normD == 0 ? hudGold : Colors.white,
          fontSize: 10.5,
          center: true,
        );
      }
    }
    canvas.restore();

    // Center compass caret & digital readout
    _drawText(
      canvas,
      '▼ ${compassDeg.toStringAsFixed(0).padLeft(3, '0')}°',
      Offset(cx, compassY - 29),
      color: hudGold,
      fontSize: 11,
      center: true,
    );

    // 3. Center Artificial Horizon, Pitch Ladder & Bank Roll Indicator
    canvas.save();
    canvas.translate(cx, cy);
    canvas.rotate(rollDeg * math.pi / 180.0);

    // Horizon wings
    final horizonOffset = (pitchDeg * 2.4).clamp(-90.0, 90.0);
    final hPaint = Paint()
      ..color = hudCyan
      ..strokeWidth = 1.6;
    canvas.drawLine(
      Offset(-95, horizonOffset),
      Offset(-28, horizonOffset),
      hPaint,
    );
    canvas.drawLine(
      Offset(28, horizonOffset),
      Offset(95, horizonOffset),
      hPaint,
    );
    // Horizon tick marks
    canvas.drawLine(
      Offset(-28, horizonOffset),
      Offset(-28, horizonOffset + 7),
      hPaint,
    );
    canvas.drawLine(
      Offset(28, horizonOffset),
      Offset(28, horizonOffset + 7),
      hPaint,
    );

    // Pitch ladder bars (-20°, -10°, +10°, +20°)
    for (final pStep in const <int>[-20, -10, 10, 20]) {
      final py = horizonOffset - pStep * 2.4;
      if (py.abs() > 85) continue;
      canvas.drawLine(Offset(-42, py), Offset(-18, py), faintPaint);
      canvas.drawLine(Offset(18, py), Offset(42, py), faintPaint);
      _drawText(
        canvas,
        '${pStep > 0 ? '+' : ''}$pStep',
        Offset(48, py - 6),
        color: hudCyan,
        fontSize: 9,
      );
    }
    canvas.restore();

    // Center gimbal crosshair & target lock circle
    canvas.drawCircle(
      Offset(cx, cy),
      15.0,
      Paint()
        ..color = hudGold.withValues(alpha: 0.75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    canvas.drawCircle(Offset(cx, cy), 2.5, Paint()..color = hudGold);

    // 4. Left Vertical Speed Tape (m/s & km/h)
    final leftTapeX = frameRect.left + 20.0;
    canvas.drawLine(
      Offset(leftTapeX, cy - 85),
      Offset(leftTapeX, cy + 85),
      linePaint,
    );
    for (var sTick = -2; sTick <= 2; sTick++) {
      final ty = cy + sTick * 34.0;
      canvas.drawLine(
        Offset(leftTapeX, ty),
        Offset(leftTapeX + 8, ty),
        linePaint,
      );
    }
    _drawText(
      canvas,
      'SPD  ${spd.toStringAsFixed(1)} m/s',
      Offset(leftTapeX + 14, cy - 15),
      color: Colors.white,
      fontSize: 11.5,
    );
    _drawText(
      canvas,
      '${(spd * 3.6).toStringAsFixed(0)} km/h',
      Offset(leftTapeX + 14, cy + 1),
      color: hudCyan,
      fontSize: 10.0,
    );

    // 5. Right Vertical Altitude & Gimbal Pitch Tape
    final rightTapeX = frameRect.right - 20.0;
    canvas.drawLine(
      Offset(rightTapeX, cy - 85),
      Offset(rightTapeX, cy + 85),
      linePaint,
    );
    for (var aTick = -2; aTick <= 2; aTick++) {
      final ty = cy + aTick * 34.0;
      canvas.drawLine(
        Offset(rightTapeX - 8, ty),
        Offset(rightTapeX, ty),
        linePaint,
      );
    }
    _drawText(
      canvas,
      'ALT  ${alt.toStringAsFixed(1)} m',
      Offset(rightTapeX - 14, cy - 15),
      color: Colors.white,
      fontSize: 11.5,
      alignRight: true,
    );
    _drawText(
      canvas,
      'GIMBAL ${pitchDeg.toStringAsFixed(0)}°',
      Offset(rightTapeX - 14, cy + 1),
      color: hudGold,
      fontSize: 10.0,
      alignRight: true,
    );

    // 6. Top-Left & Top-Right Viewfinder Corner Telemetry Badges
    // Blinking REC indicator + Timecode + 4K 60FPS
    final recOn = ((t * 2.0).floor() % 2 == 0);
    final recDotPos = Offset(frameRect.left + 18, frameRect.top + 18);
    if (recOn) {
      canvas.drawCircle(
        recDotPos,
        5.2,
        Paint()..color = const Color(0xFFFF3B30),
      );
    }
    final mins = (t ~/ 60).toString().padLeft(2, '0');
    final secs = (t.floor() % 60).toString().padLeft(2, '0');
    final frames = ((t * 60).floor() % 60).toString().padLeft(2, '0');
    _drawText(
      canvas,
      'REC  00:$mins:$secs:$frames  •  4K 60FPS HDR  •  ISO 100',
      Offset(frameRect.left + 30, frameRect.top + 11),
      color: Colors.white,
      fontSize: 11.0,
    );

    // Top-Right Drone Battery, GPS Satellites & Signal Telemetry
    _drawText(
      canvas,
      'GPS 18 SAT  •  RC LINK 100%  •  BAT 94% (24.6V)',
      Offset(frameRect.right - 16, frameRect.top + 11),
      color: hudCyan,
      fontSize: 11.0,
      alignRight: true,
    );

    // 7. Bottom-Left & Bottom-Right Viewfinder Coordinates & Target Lock
    final lat = 7.0385 - pos.z * 0.000045;
    final lon = 122.2140 + pos.x * 0.000045;
    _drawText(
      canvas,
      'ZAMBOANGA GPS: ${lat.toStringAsFixed(5)}° N, ${lon.toStringAsFixed(5)}° E  •  XYZ (${pos.x.toStringAsFixed(0)}, ${pos.y.toStringAsFixed(0)}, ${pos.z.toStringAsFixed(0)})',
      Offset(frameRect.left + 16, frameRect.bottom - 24),
      color: Colors.white70,
      fontSize: 10.5,
    );

    final modeTag = drone.isAutoTour
        ? 'MODE: 11-ISLAS AUTO-SPLINE TOUR (${drone.tourSpeedMultiplier.toStringAsFixed(1)}x)'
        : 'MODE: MANUAL 6-DOF FREE-FLIGHT';
    _drawText(
      canvas,
      '$modeTag  •  TARGET: ISLA #${isla.id} ${isla.name.toUpperCase()}',
      Offset(frameRect.right - 16, frameRect.bottom - 24),
      color: hudGold,
      fontSize: 10.5,
      alignRight: true,
    );
  }

  @override
  bool shouldRepaint(covariant _DroneSimulationHudPainter oldDelegate) => true;
}

/// Separate Widescreen Cinema Letterbox & Director's Shot Overlay for
/// **Cinematic Montage Mode** (`DemoPhase.montage`).
class _CinematicMontageOverlay extends StatelessWidget {
  const _CinematicMontageOverlay({required this.world});

  final IslandWorld world;

  @override
  Widget build(BuildContext context) {
    final fadeAlpha = world.montage.cutFadeOpacity;

    // Clean cinematic view: no text or on-screen controls, only the
    // black crossfade curtain at shot transitions and plain letterbox bars.
    const bar = ColoredBox(color: Color(0xF2020B12));
    return Stack(
      fit: StackFit.expand,
      children: [
        if (fadeAlpha > 0.01)
          IgnorePointer(
            child: Container(
              color: Colors.black.withValues(alpha: fadeAlpha * 0.85),
            ),
          ),
        const Positioned(top: 0, left: 0, right: 0, height: 68, child: bar),
        const Positioned(bottom: 0, left: 0, right: 0, height: 68, child: bar),
        const Positioned(
          bottom: 16,
          left: 20,
          child: IgnorePointer(child: _BottomTitle()),
        ),
        const Positioned(
          bottom: 16,
          right: 20,
          child: IgnorePointer(child: _EscExitHint()),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Simplified corner-chip HUD: location chip (top-left), mini radar (top-right)
// and a single contextual key-hint line (bottom-center).
// ---------------------------------------------------------------------------

const Color _hudPanel = Color(0xA0081420);
const Color _hudAccent = Color(0xFF5FE0CF);

class _BottomTitle extends StatelessWidget {
  const _BottomTitle();

  @override
  Widget build(BuildContext context) {
    const shadow = [Shadow(color: Colors.black87, blurRadius: 6)];
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Once Islas  ·  Flutter Scene x Gemini 4 Game Demo',
          style: TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.4,
            shadows: shadow,
          ),
        ),
        SizedBox(height: 2),
        Text(
          'Google DevFest ZamPen 2026',
          style: TextStyle(
            color: Colors.white70,
            fontSize: 12,
            letterSpacing: 0.4,
            shadows: shadow,
          ),
        ),
      ],
    );
  }
}

class _KeyChip extends StatelessWidget {
  const _KeyChip(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: Colors.white54, width: 0.8),
      ),
      child: Text(
        label,
        style: const TextStyle(color: Colors.white, fontSize: 11),
      ),
    );
  }
}

class _HelpButton extends StatelessWidget {
  const _HelpButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const shadow = [Shadow(color: Colors.black87, blurRadius: 6)];
    return GestureDetector(
      onTap: onTap,
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Press',
            style: TextStyle(
              color: Colors.white,
              fontSize: 12,
              shadows: shadow,
            ),
          ),
          SizedBox(width: 6),
          _KeyChip('H'),
          SizedBox(width: 6),
          Text(
            'to help',
            style: TextStyle(
              color: Colors.white,
              fontSize: 12,
              shadows: shadow,
            ),
          ),
        ],
      ),
    );
  }
}

class _ControlsHelpPanel extends StatelessWidget {
  const _ControlsHelpPanel({required this.onClose});

  final VoidCallback onClose;

  static const List<(String, List<(List<String>, String)>)> _sections = [
    (
      'Basic',
      [
        (['W', 'A', 'S', 'D'], 'Walk'),
        (['Shift'], 'Run (hold)'),
        (['R'], 'Toggle run'),
        (['Space'], 'Jump'),
        (['Drag'], 'Look around'),
        (['E'], 'Board or leave the vinta'),
        (['M'], 'Map'),
      ],
    ),
    (
      'Sailing',
      [
        (['W', 'S'], 'Throttle'),
        (['A', 'D'], 'Steer'),
        (['E'], 'Anchor and explore'),
      ],
    ),
    (
      'Drone',
      [
        (['V'], 'Drone camera on or off'),
        (['P'], 'Free flight or auto tour'),
        (['[', ']'], 'Previous or next island'),
        (['W', 'A', 'S', 'D'], 'Fly'),
        (['Space'], 'Ascend'),
        (['C', 'Q'], 'Descend'),
        (['Shift'], 'Turbo'),
      ],
    ),
    (
      'Others',
      [
        (['T'], 'Sunset or daylight'),
        (['K'], 'Cinematic montage'),
        (['U'], 'Mute audio'),
        (['H'], 'Toggle help'),
        (['Esc'], 'Close or exit'),
        (['Space'], 'Pause montage'),
        (['[', ']'], 'Previous or next shot'),
      ],
    ),
  ];

  Widget _section((String, List<(List<String>, String)>) section) {
    return SizedBox(
      width: 270,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            section.$1,
            style: const TextStyle(
              color: _hudAccent,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          for (final row in section.$2)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  SizedBox(
                    width: 112,
                    child: Wrap(
                      spacing: 3,
                      runSpacing: 3,
                      children: [for (final k in row.$1) _KeyChip(k)],
                    ),
                  ),
                  Expanded(
                    child: Text(
                      row.$2,
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onClose,
      child: Container(
        color: const Color(0x99000000),
        alignment: Alignment.center,
        child: GestureDetector(
          onTap: () {},
          child: Container(
            constraints: const BoxConstraints(maxWidth: 640, maxHeight: 560),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xF0081420),
              borderRadius: BorderRadius.circular(14),
            ),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      const Text(
                        'Controls',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        onPressed: onClose,
                        tooltip: 'Close',
                        iconSize: 18,
                        color: Colors.white70,
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 28,
                    runSpacing: 18,
                    children: [for (final s in _sections) _section(s)],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EscExitHint extends StatelessWidget {
  const _EscExitHint();

  @override
  Widget build(BuildContext context) {
    return const Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Press', style: TextStyle(color: Colors.white70, fontSize: 12)),
        SizedBox(width: 6),
        _KeyChip('Esc'),
        SizedBox(width: 6),
        Text('to exit', style: TextStyle(color: Colors.white70, fontSize: 12)),
      ],
    );
  }
}
