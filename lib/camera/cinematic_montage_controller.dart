import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../world/island_terrain.dart';

/// How a montage shot is produced.
enum MontageKind {
  /// Camera path between two points, or an orbit around a centre.
  path,

  /// Dash walks along a beach; the camera tracks him.
  dashWalk,

  /// Dash stands on the shore watching the sunset while daylight turns to dusk.
  dashSunset,

  /// A banner plane is flown past the camera.
  plane,

  /// Dash sails a vinta; the camera tracks the boat.
  sailing,
}

/// A single choreographed camera shot in the Once Islas **Cinematic Montage**.
class MontageShot {
  const MontageShot({
    required this.shotNumber,
    required this.title,
    required this.subtitle,
    required this.locationLabel,
    required this.isla,
    required this.duration,
    required this.fovDegrees,
    this.kind = MontageKind.path,
    this.variant = 0,
    this.startPos,
    this.endPos,
    this.startLook,
    this.endLook,
    this.orbitCenter,
    this.orbitRadiusStart = 0.0,
    this.orbitRadiusEnd = 0.0,
    this.orbitAngleStart = 0.0,
    this.orbitAngleEnd = 0.0,
    this.orbitHeightStart = 0.0,
    this.orbitHeightEnd = 0.0,
    this.orbitLookOffset,
    this.topDownSpin = 0.0,
    this.dashWalksBelow = false,
    this.fovDegreesEnd,
  });

  final int shotNumber;
  final String title;
  final String subtitle;
  final String locationLabel;
  final OnceIslaInfo isla;
  final double duration;
  final double fovDegrees;
  final double? fovDegreesEnd;

  final MontageKind kind;

  /// Selects between camera set-ups for the same [kind].
  final int variant;

  // Straight camera path (and look path)
  final vm.Vector3? startPos;
  final vm.Vector3? endPos;
  final vm.Vector3? startLook;
  final vm.Vector3? endLook;

  // Orbit path (used instead of the straight path when the radius is > 0)
  final vm.Vector3? orbitCenter;
  final double orbitRadiusStart;
  final double orbitRadiusEnd;
  final double orbitAngleStart;
  final double orbitAngleEnd;
  final double orbitHeightStart;
  final double orbitHeightEnd;
  final vm.Vector3? orbitLookOffset;

  /// Radians the camera "up" vector turns over the shot (for straight-down shots).
  final double topDownSpin;

  /// `true` when Dash should be walking on the beach below this path shot.
  final bool dashWalksBelow;

  bool get isOrbit => orbitRadiusStart > 0.0;
  bool get isDynamic => kind != MontageKind.path;
}

/// Separate **Cinematic Montage** director controller. It plays a curated
/// sequence of film shots: aerial orbits, Dash walking on the beach with the
/// horizon behind him, the banner planes flying past, a top-down drone rise,
/// Dash sailing a vinta, and a daylight-to-sunset sequence where Dash relaxes
/// and watches the sun go down.
///
/// Shots of a dynamic [MontageKind] are staged and framed by `IslandWorld`
/// (which knows where Dash, the planes and the vinta are); it pushes the camera
/// into this controller through [setDynamicCamera].
class CinematicMontageController {
  CinematicMontageController() {
    _buildMontageShots();
  }

  final List<MontageShot> _shots = <MontageShot>[];
  List<MontageShot> get shots => _shots;

  int _currentShotIndex = 0;
  int get currentShotIndex => _currentShotIndex;

  MontageShot get currentShot => _shots[_currentShotIndex];

  double _shotElapsed = 0.0;
  double get shotElapsed => _shotElapsed;

  bool _isPaused = false;
  bool get isPaused => _isPaused;

  vm.Vector3 _position = vm.Vector3(0.0, 5.0, 12.0);
  vm.Vector3 get position => _position.clone();

  vm.Vector3 _lookTarget = vm.Vector3(0.0, 1.5, 0.0);
  vm.Vector3 get lookTarget => _lookTarget.clone();

  vm.Vector3 _up = vm.Vector3(0.0, 1.0, 0.0);

  double _activeFovDegrees = 52.0;

  /// Normalized progress `[0.0 .. 1.0]` within the active shot.
  double get shotProgress {
    final dur = currentShot.duration;
    return dur > 0 ? (_shotElapsed / dur).clamp(0.0, 1.0) : 0.0;
  }

  /// Crossfade black curtain opacity `[0.0 .. 1.0]` at the first and last `0.45s` of each shot cut.
  double get cutFadeOpacity {
    const fadeWindow = 0.45;
    final dur = currentShot.duration;
    if (_shotElapsed < fadeWindow) {
      return (1.0 - (_shotElapsed / fadeWindow)).clamp(0.0, 1.0);
    }
    if (dur - _shotElapsed < fadeWindow) {
      return (1.0 - ((dur - _shotElapsed) / fadeWindow)).clamp(0.0, 1.0);
    }
    return 0.0;
  }

  /// Active heading in radians for the radar minimap.
  double get headingRadians {
    final dir = _lookTarget - _position;
    return math.atan2(dir.x, dir.z);
  }

  OnceIslaInfo get activeIsla => currentShot.isla;

  // ---------------------------------------------------------------------
  // Shot list
  // ---------------------------------------------------------------------
  void _buildMontageShots() {
    _shots.clear();
    final islas = IslandTerrain.islas;
    var n = 0;
    void add(MontageShot shot) => _shots.add(shot);

    // 1. Opening: a descending aerial orbit around Sallangan and its pier
    add(
      MontageShot(
        shotNumber: ++n,
        title: 'SALLANGAN FROM ABOVE',
        subtitle: 'A sweeping descent over the port gateway',
        locationLabel: 'Isla #1 • Sallangan',
        isla: islas[0],
        duration: 9.0,
        fovDegrees: 58.0,
        fovDegreesEnd: 48.0,
        orbitCenter: vm.Vector3(2.0, 1.0, -22.0),
        orbitRadiusStart: 95.0,
        orbitRadiusEnd: 46.0,
        orbitAngleStart: -2.6,
        orbitAngleEnd: -1.05,
        orbitHeightStart: 62.0,
        orbitHeightEnd: 13.0,
        orbitLookOffset: vm.Vector3(0.0, 2.0, 0.0),
      ),
    );

    // 2. Dash walks the shore, horizon behind him (side tracking)
    add(
      MontageShot(
        shotNumber: ++n,
        title: 'A WALK ALONG THE SHORE',
        subtitle: 'Dash strolls the beach with the horizon behind',
        locationLabel: 'Baguias Shore',
        isla: islas[6],
        kind: MontageKind.dashWalk,
        variant: 0,
        duration: 7.0,
        fovDegrees: 46.0,
      ),
    );

    // 3. Dash walks away along the shore (low rear three-quarter)
    add(
      MontageShot(
        shotNumber: ++n,
        title: 'TOWARD THE HORIZON',
        subtitle: 'Footprints in the sand and open sea ahead',
        locationLabel: 'Baguias Shore',
        isla: islas[6],
        kind: MontageKind.dashWalk,
        variant: 1,
        duration: 7.0,
        fovDegrees: 52.0,
      ),
    );

    // 4. Banner plane passes over the sea (ground pan)
    add(
      MontageShot(
        shotNumber: ++n,
        title: 'GOOGLE DEVFEST ZAMPEN 2026',
        subtitle: 'The banner plane crosses the sky',
        locationLabel: 'Baguias Shore',
        isla: islas[6],
        kind: MontageKind.plane,
        variant: 0,
        duration: 9.0,
        fovDegrees: 44.0,
      ),
    );

    // 5. Chase camera circling the banner plane
    add(
      MontageShot(
        shotNumber: ++n,
        title: 'IN THE AIR',
        subtitle: 'Flying alongside the banner plane',
        locationLabel: 'Over the Archipelago',
        isla: islas[6],
        kind: MontageKind.plane,
        variant: 1,
        duration: 8.5,
        fovDegrees: 54.0,
      ),
    );

    // 6. Top-down drone shot rising straight up over Dash on the beach
    add(
      MontageShot(
        shotNumber: ++n,
        title: 'STRAIGHT UP',
        subtitle: 'A vertical drone rise over the shore',
        locationLabel: 'Baguias Shore',
        isla: islas[6],
        dashWalksBelow: true,
        startPos: vm.Vector3(24.0, 6.5, -182.0),
        endPos: vm.Vector3(24.0, 190.0, -182.0),
        startLook: vm.Vector3(24.0, 0.0, -182.0),
        endLook: vm.Vector3(24.0, 0.0, -182.0),
        topDownSpin: 1.1,
        duration: 9.0,
        fovDegrees: 62.0,
        fovDegreesEnd: 74.0,
      ),
    );

    // 7. Bisaya-Bisaya sea cliffs: low orbit rising over the stacks
    add(
      MontageShot(
        shotNumber: ++n,
        title: 'CLIFFS OF BISAYA-BISAYA',
        subtitle: 'Sea stacks seen from a rising orbit',
        locationLabel: 'Isla #5 • Bisaya-Bisaya',
        isla: islas[4],
        duration: 7.5,
        fovDegrees: 54.0,
        orbitCenter: vm.Vector3(440.0, 6.0, -40.0),
        orbitRadiusStart: 120.0,
        orbitRadiusEnd: 92.0,
        orbitAngleStart: 0.3,
        orbitAngleEnd: 1.55,
        orbitHeightStart: 20.0,
        orbitHeightEnd: 44.0,
        orbitLookOffset: vm.Vector3(0.0, 4.0, 0.0),
      ),
    );

    // 8. Lambang-Lambang tombolo: orbit over the sand bridge
    add(
      MontageShot(
        shotNumber: ++n,
        title: 'TWIN ISLETS',
        subtitle: 'The sandbar bridge of Lambang-Lambang',
        locationLabel: 'Isla #6 • Lambang-Lambang',
        isla: islas[5],
        duration: 7.0,
        fovDegrees: 52.0,
        orbitCenter: vm.Vector3(-168.0, 2.0, -128.0),
        orbitRadiusStart: 100.0,
        orbitRadiusEnd: 66.0,
        orbitAngleStart: 5.2,
        orbitAngleEnd: 6.35,
        orbitHeightStart: 34.0,
        orbitHeightEnd: 14.0,
        orbitLookOffset: vm.Vector3(0.0, 2.0, 0.0),
      ),
    );

    // 9. Dash sails the vinta: low camera ahead of the bow
    add(
      MontageShot(
        shotNumber: ++n,
        title: 'SAILING THE VINTA',
        subtitle: 'Dash at the helm',
        locationLabel: 'Baguias Waters',
        isla: islas[6],
        kind: MontageKind.sailing,
        variant: 0,
        duration: 8.5,
        fovDegrees: 56.0,
      ),
    );

    // 10. Vinta from the side, rising away
    add(
      MontageShot(
        shotNumber: ++n,
        title: 'UNDER SAIL',
        subtitle: 'The vinta cuts across the strait',
        locationLabel: 'Baguias Waters',
        isla: islas[6],
        kind: MontageKind.sailing,
        variant: 1,
        duration: 8.5,
        fovDegrees: 50.0,
      ),
    );

    // 11. Daylight turns to dusk while Dash watches the sunset
    add(
      MontageShot(
        shotNumber: ++n,
        title: 'SUNSET',
        subtitle: 'Dash relaxes as the day fades',
        locationLabel: 'Baguias Shore',
        isla: islas[6],
        kind: MontageKind.dashSunset,
        duration: 17.0,
        fovDegrees: 60.0,
        fovDegreesEnd: 52.0,
      ),
    );

    // 12. Finale: a pull-back crane over the archipelago in the sunset light
    add(
      MontageShot(
        shotNumber: ++n,
        title: 'ONCE ISLAS',
        subtitle: 'The archipelago at dusk',
        locationLabel: 'Once Islas',
        isla: islas[6],
        duration: 10.0,
        fovDegrees: 50.0,
        fovDegreesEnd: 60.0,
        startPos: vm.Vector3(-24.0, 1.9, -178.0),
        endPos: vm.Vector3(14.0, 38.0, -118.0),
        startLook: vm.Vector3(-44.0, 3.2, -250.0),
        endLook: vm.Vector3(-48.0, 4.0, -250.0),
      ),
    );
  }

  // ---------------------------------------------------------------------
  // Transport
  // ---------------------------------------------------------------------

  /// Starts the Cinematic Montage from shot 1.
  void activate({OnceIslaInfo? startIsla}) {
    _isPaused = false;
    _currentShotIndex = 0;
    _shotElapsed = 0.0;
    _evaluateCurrentShot();
  }

  void togglePause() {
    _isPaused = !_isPaused;
  }

  void nextShot() {
    _currentShotIndex = (_currentShotIndex + 1) % _shots.length;
    _shotElapsed = 0.0;
    _evaluateCurrentShot();
  }

  void previousShot() {
    _currentShotIndex =
        (_currentShotIndex - 1 + _shots.length) % _shots.length;
    _shotElapsed = 0.0;
    _evaluateCurrentShot();
  }

  void jumpToShot(int index) {
    if (index < 0 || index >= _shots.length) return;
    _currentShotIndex = index;
    _shotElapsed = 0.0;
    _evaluateCurrentShot();
  }

  bool handleKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.keyP) {
      togglePause();
      return true;
    }
    if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.bracketRight ||
        key == LogicalKeyboardKey.period ||
        key == LogicalKeyboardKey.keyD) {
      nextShot();
      return true;
    }
    if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.bracketLeft ||
        key == LogicalKeyboardKey.comma ||
        key == LogicalKeyboardKey.keyA) {
      previousShot();
      return true;
    }
    return false;
  }

  void update(double dt) {
    if (dt <= 0.0) return;
    if (!_isPaused) {
      _shotElapsed += math.min(dt, 0.05);
      if (_shotElapsed >= currentShot.duration) {
        _currentShotIndex = (_currentShotIndex + 1) % _shots.length;
        _shotElapsed = 0.0;
      }
    }
    _evaluateCurrentShot();
  }

  // ---------------------------------------------------------------------
  // Camera
  // ---------------------------------------------------------------------

  /// Used by `IslandWorld` for dynamic shots (Dash, planes, vinta).
  void setDynamicCamera(
    vm.Vector3 position,
    vm.Vector3 look, {
    double? fovDegrees,
  }) {
    _position = position.clone();
    _lookTarget = look.clone();
    _up = vm.Vector3(0.0, 1.0, 0.0);
    _activeFovDegrees = fovDegrees ?? _blendedFov(currentShot);
  }

  double _blendedFov(MontageShot shot) {
    final end = shot.fovDegreesEnd;
    if (end == null) return shot.fovDegrees;
    final u = shotProgress;
    final s = u * u * (3.0 - 2.0 * u);
    return shot.fovDegrees + (end - shot.fovDegrees) * s;
  }

  void _evaluateCurrentShot() {
    final shot = currentShot;
    if (shot.isDynamic) return; // framed by the world each tick
    final u = shotProgress;
    // Gentle C1 smoothstep mixed with linear motion so the camera is always moving
    final smoothU = u * 0.35 + (u * u * (3.0 - 2.0 * u)) * 0.65;

    vm.Vector3 pos;
    vm.Vector3 look;
    if (shot.isOrbit && shot.orbitCenter != null) {
      final c = shot.orbitCenter!;
      final radius =
          shot.orbitRadiusStart +
          (shot.orbitRadiusEnd - shot.orbitRadiusStart) * smoothU;
      final angle =
          shot.orbitAngleStart +
          (shot.orbitAngleEnd - shot.orbitAngleStart) * smoothU;
      final h =
          shot.orbitHeightStart +
          (shot.orbitHeightEnd - shot.orbitHeightStart) * smoothU;
      pos = vm.Vector3(
        c.x + math.sin(angle) * radius,
        c.y + h,
        c.z + math.cos(angle) * radius,
      );
      look = c + (shot.orbitLookOffset ?? vm.Vector3.zero());
    } else {
      final sp = shot.startPos ?? vm.Vector3(0.0, 6.0, 12.0);
      final ep = shot.endPos ?? sp;
      final sl = shot.startLook ?? vm.Vector3.zero();
      final el = shot.endLook ?? sl;
      pos = sp * (1.0 - smoothU) + ep * smoothU;
      look = sl * (1.0 - smoothU) + el * smoothU;
    }

    final floorY = IslandTerrain.sampleSandHeight(pos.x, pos.z) + 1.15;
    _position = vm.Vector3(pos.x, math.max(pos.y, math.max(1.25, floorY)), pos.z);
    _lookTarget = look;
    _activeFovDegrees = _blendedFov(shot);

    if (shot.topDownSpin != 0.0) {
      final a = shot.topDownSpin * smoothU;
      _up = vm.Vector3(math.sin(a), 0.0, math.cos(a));
    } else {
      _up = vm.Vector3(0.0, 1.0, 0.0);
    }
  }

  PerspectiveCamera buildCamera() {
    return PerspectiveCamera(
      position: _position,
      target: _lookTarget,
      up: _up,
      fovRadiansY: _activeFovDegrees * math.pi / 180.0,
    );
  }
}
