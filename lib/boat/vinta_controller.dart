import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../ocean/wave_field.dart';
import '../world/island_terrain.dart';

/// Controls the traditional Zamboanga vinta outrigger boat:
/// - 3-point analytic CPU Gerstner buoyancy (bow, port katig, starboard katig)
/// - Boarding transition from the wooden jetty (`E` key)
/// - Sail throttle (`W`/`S`), rudder steering (`A`/`D`), and free mouse look
/// - Horizon-damped first-person deck camera (25% pitch/roll coupling)
/// - Arrival & docking trigger at the second islet (`IslandTerrain.islandBCenter`).
class VintaController {
  VintaController({required this.node}) {
    resetToMooring();
  }

  /// The vessel node currently driven by this controller (swappable, see [adoptVessel]).
  Node node;

  /// World scale of the vessel currently being driven.
  double _vesselScale = vintaScale;

  /// Uniform world scale applied to the vinta so its carved wooden hull (~2.15m
  /// beam, ~12.6m length) comfortably seats Dash inside the cockpit.
  static const double vintaScale = 1.85;

  /// Moored position beside the deep-water end of Island A's wooden jetty.
  static final vm.Vector3 mooredPosition = vm.Vector3(4.45, 0.0, -30.5);

  /// Interaction radius from the vinta center within which the player can press `E`.
  static const double boardingRadius = 6.2;

  /// Arrival radius from Island B's center `(0, -140)` that triggers docking.
  static const double dockingRadius = 25.0;

  vm.Vector3 _position = mooredPosition.clone();
  double _heading = math.pi; // +Z local bow pointed toward -Z (Island B)
  double _speed = 0.0;
  double _yawRate = 0.0;

  // Smoothed 3-point buoyancy state
  double _heave = 0.0;
  double _pitch = 0.0;
  double _roll = 0.0;

  // Free-look yaw/pitch offsets while standing/sitting at the vinta helm
  double _lookYawOffset = 0.0;
  double _lookPitch = -0.04;
  double _boardingLerp = 0.0;
  vm.Vector3 _boardingStartEye = vm.Vector3.zero();

  final Set<LogicalKeyboardKey> _heldKeys = <LogicalKeyboardKey>{};
  final vm.Vector2 _touchSteerThrottle = vm.Vector2.zero();

  /// Current vinta world position.
  vm.Vector3 get position => _position.clone();

  /// Current vinta forward speed in `m/s`.
  double get speed => _speed;

  /// Current distance in meters to the destination islet (Island B).
  double get distanceToDestination {
    final dx = _position.x - IslandTerrain.islandBCenter.x;
    final dz = _position.z - IslandTerrain.islandBCenter.y;
    return math.sqrt(dx * dx + dz * dz);
  }

  /// Returns `true` if a walking player at `playerXZ` is close enough to board.
  bool canBoardFrom(vm.Vector2 playerXZ) {
    final dx = playerXZ.x - _position.x;
    final dz = playerXZ.y - _position.z;
    return math.sqrt(dx * dx + dz * dz) <= boardingRadius;
  }

  /// Returns `true` when the vinta is in shallow coastal water, over a sandbar,
  /// or beside any of the 11 islands where Dash can anchor and disembark (`E`).
  bool get canDisembark {
    final h = IslandTerrain.sampleSandHeight(_position.x, _position.z);
    if (h >= -2.65) return true;
    return IslandTerrain.findActiveIsla(
          _position.x,
          _position.z,
          extraMargin: 16.0,
        ) !=
        null;
  }

  /// Switches the controller over to another vessel `newNode` (any boat in the
  /// archipelago) at `newPosition` facing `newHeading`.
  void adoptVessel({
    required Node newNode,
    required double scale,
    required vm.Vector3 newPosition,
    required double newHeading,
  }) {
    node = newNode;
    _vesselScale = scale;
    _position = vm.Vector3(newPosition.x, newPosition.y, newPosition.z);
    _heading = newHeading;
    _speed = 0.0;
    _yawRate = 0.0;
    _heldKeys.clear();
    _touchSteerThrottle.setZero();
    _applyNodeTransform();
  }

  /// Pushes the vessel by `(dx, dz)` (vessel-vessel collision response) if the
  /// destination is still open water, and bleeds off some speed.
  void nudge(double dx, double dz) {
    final nx = _position.x + dx;
    final nz = _position.z + dz;
    if (IslandTerrain.sampleSandHeight(nx, nz) < -0.22) {
      _position.x = nx;
      _position.z = nz;
    }
    _speed *= 0.92;
  }

  /// Anchors the vinta at open-world coordinates `(x, z)` with `heading`.
  void anchorAt(double x, double z, {double heading = math.pi}) {
    _position = vm.Vector3(x, _heave, z);
    _heading = heading;
    _speed = 0.0;
    _yawRate = 0.0;
    _heldKeys.clear();
    _touchSteerThrottle.setZero();
    _applyNodeTransform();
  }

  /// Current heading in radians (`math.pi` = north `-Z`).
  double get heading => _heading;

  /// Resets the vinta back to its jetty mooring on Island A.
  void resetToMooring() {
    _position = mooredPosition.clone();
    _heading = math.pi;
    _speed = 0.0;
    _yawRate = 0.0;
    _heave = 0.0;
    _pitch = 0.0;
    _roll = 0.0;
    _lookYawOffset = 0.0;
    _lookPitch = -0.04;
    _boardingLerp = 0.0;
    _heldKeys.clear();
    _touchSteerThrottle.setZero();
    _applyNodeTransform();
  }

  /// Begins boarding the vinta from `playerCameraPosition`.
  void beginBoarding(vm.Vector3 playerCameraPosition) {
    _boardingStartEye = playerCameraPosition.clone();
    _boardingLerp = 0.0;
    _lookYawOffset = 0.0;
    _lookPitch = -0.22;
    // Unfurl sail with an initial gentle breeze push
    _speed = 3.2;
    _heldKeys.clear();
  }

  /// World-space position on the vinta's forward bow deck (in front of the mast
  /// and forward crossbeam) where Dash stands while sailing.
  vm.Vector3 get helmDeckPosition {
    final sinH = math.sin(_heading);
    final cosH = math.cos(_heading);
    final bowForwardOffset = 1.58 * _vesselScale;
    return vm.Vector3(
      _position.x + bowForwardOffset * sinH,
      _position.y + 0.38 * _vesselScale,
      _position.z + bowForwardOffset * cosH,
    );
  }

  /// World-space orientation for Dash standing on the vinta deck facing the bow.
  /// Since `vinta.glb` has its bow along local `+Z` and `dash.glb` faces local `-Z`
  /// after `flutter_scene` glTF import, we add `math.pi` to `_heading` so Dash
  /// looks forward toward the bow while sailing.
  vm.Quaternion get dashDeckRotation {
    final qYaw = vm.Quaternion.axisAngle(
      vm.Vector3(0.0, 1.0, 0.0),
      _heading + math.pi,
    );
    final qPitch = vm.Quaternion.axisAngle(vm.Vector3(1.0, 0.0, 0.0), _pitch);
    final qRoll = vm.Quaternion.axisAngle(vm.Vector3(0.0, 0.0, 1.0), -_roll);
    return qYaw * qPitch * qRoll;
  }

  /// World-space orientation of the vinta hull.
  vm.Quaternion get hullRotation {
    final qYaw = vm.Quaternion.axisAngle(vm.Vector3(0.0, 1.0, 0.0), _heading);
    final qPitch = vm.Quaternion.axisAngle(vm.Vector3(1.0, 0.0, 0.0), -_pitch);
    final qRoll = vm.Quaternion.axisAngle(vm.Vector3(0.0, 0.0, 1.0), _roll);
    return qYaw * qPitch * qRoll;
  }

  bool handleKeyEvent(KeyEvent event) {
    final key = event.logicalKey;
    if (key != LogicalKeyboardKey.keyW &&
        key != LogicalKeyboardKey.keyS &&
        key != LogicalKeyboardKey.keyA &&
        key != LogicalKeyboardKey.keyD &&
        key != LogicalKeyboardKey.arrowUp &&
        key != LogicalKeyboardKey.arrowDown &&
        key != LogicalKeyboardKey.arrowLeft &&
        key != LogicalKeyboardKey.arrowRight) {
      return false;
    }
    if (event is KeyDownEvent || event is KeyRepeatEvent) {
      _heldKeys.add(key);
    } else if (event is KeyUpEvent) {
      _heldKeys.remove(key);
    }
    return true;
  }

  void look(Offset delta) {
    const sensitivity = 0.004;
    _lookYawOffset = (_lookYawOffset + delta.dx * sensitivity).clamp(-2.6, 2.6);
    _lookPitch = (_lookPitch - delta.dy * sensitivity).clamp(-0.75, 0.15);
  }

  void setTouchControls(vm.Vector2 steerThrottle) {
    _touchSteerThrottle.setFrom(steerThrottle);
  }

  /// Updates 3-point Gerstner buoyancy and (when `isSailing` is true) sail/rudder
  /// kinematics. Returns `true` when the vinta reaches Island B's docking radius.
  bool update(double dt, double elapsedSeconds, {required bool isSailing}) {
    final clampedDt = dt.clamp(0.0, 0.05);

    if (isSailing) {
      _boardingLerp = (_boardingLerp + clampedDt * 2.2).clamp(0.0, 1.0);

      var throttle = _touchSteerThrottle.y;
      if (_heldKeys.contains(LogicalKeyboardKey.keyW) ||
          _heldKeys.contains(LogicalKeyboardKey.arrowUp)) {
        throttle += 1.0;
      }
      if (_heldKeys.contains(LogicalKeyboardKey.keyS) ||
          _heldKeys.contains(LogicalKeyboardKey.arrowDown)) {
        throttle -= 1.0;
      }
      throttle = throttle.clamp(-1.0, 1.0);

      var steer = _touchSteerThrottle.x;
      if (_heldKeys.contains(LogicalKeyboardKey.keyA) ||
          _heldKeys.contains(LogicalKeyboardKey.arrowLeft)) {
        steer -= 1.0;
      }
      if (_heldKeys.contains(LogicalKeyboardKey.keyD) ||
          _heldKeys.contains(LogicalKeyboardKey.arrowRight)) {
        steer += 1.0;
      }
      steer = steer.clamp(-1.0, 1.0);

      // Target cruising speed under trade wind is 6.5 m/s, boostable to 14.0 m/s with W
      final targetSpeed = throttle >= 0.0
          ? 6.0 + throttle * 8.0
          : (6.0 + throttle * 6.0).clamp(0.0, 6.0);
      _speed += (targetSpeed - _speed) * math.min(1.0, clampedDt * 2.6);

      final targetYawRate = -steer * 0.92;
      _yawRate += (targetYawRate - _yawRate) * math.min(1.0, clampedDt * 4.5);
      _heading += _yawRate * clampedDt;

      // Local +Z is the vinta bow direction
      final forwardX = math.sin(_heading);
      final forwardZ = math.cos(_heading);

      final nextX =
          (_position.x + forwardX * _speed * clampedDt).clamp(-480.0, 560.0);
      final nextZ =
          (_position.z + forwardZ * _speed * clampedDt).clamp(-590.0, 140.0);

      // Universal 11-island & sandbar shallow-draft hull collision:
      // Vinta can glide over submerged sandbars up to -0.22m water depth,
      // and smoothly slides along dry island shorelines without running aground.
      if (IslandTerrain.sampleSandHeight(nextX, nextZ) < -0.22) {
        _position.x = nextX;
        _position.z = nextZ;
      } else if (IslandTerrain.sampleSandHeight(nextX, _position.z) < -0.22) {
        _position.x = nextX;
      } else if (IslandTerrain.sampleSandHeight(_position.x, nextZ) < -0.22) {
        _position.z = nextZ;
      } else {
        _speed *= 0.65;
      }
    }

    // 3-Point Analytic CPU Gerstner Buoyancy
    final sinH = math.sin(_heading);
    final cosH = math.cos(_heading);

    // Local (+X right, +Z bow) transformed to world (x, z)
    vm.Vector2 toWorldXZ(double lx, double lz) {
      return vm.Vector2(
        _position.x + lx * cosH + lz * sinH,
        _position.z - lx * sinH + lz * cosH,
      );
    }

    final bowXZ = toWorldXZ(0.0, 2.8);
    final sternXZ = toWorldXZ(0.0, -2.6);
    final portKatigXZ = toWorldXZ(2.15, -0.2);
    final stbdKatigXZ = toWorldXZ(-2.15, -0.2);

    double dampingAt(vm.Vector2 xz) {
      final sandH = IslandTerrain.sampleSandHeight(xz.x, xz.y);
      final depth = math.max(0.0, -sandH);
      final t = (depth / 1.8).clamp(0.0, 1.0);
      return t * t * (3.0 - 2.0 * t);
    }

    final hBow = WaveField.sampleAt(
      bowXZ.x,
      bowXZ.y,
      elapsedSeconds,
      shallowDamping: dampingAt(bowXZ),
    ).height;
    final hStern = WaveField.sampleAt(
      sternXZ.x,
      sternXZ.y,
      elapsedSeconds,
      shallowDamping: dampingAt(sternXZ),
    ).height;
    final hPort = WaveField.sampleAt(
      portKatigXZ.x,
      portKatigXZ.y,
      elapsedSeconds,
      shallowDamping: dampingAt(portKatigXZ),
    ).height;
    final hStbd = WaveField.sampleAt(
      stbdKatigXZ.x,
      stbdKatigXZ.y,
      elapsedSeconds,
      shallowDamping: dampingAt(stbdKatigXZ),
    ).height;

    final targetHeave = (hBow + hStern + hPort + hStbd) * 0.25 + 0.08;
    final targetPitch = math.atan2(hBow - hStern, 5.4);
    final targetRoll = math.atan2(hStbd - hPort, 4.3);

    final smooth = math.min(1.0, clampedDt * 8.5);
    _heave += (targetHeave - _heave) * smooth;
    _pitch += (targetPitch - _pitch) * smooth;
    _roll += (targetRoll - _roll) * smooth;

    _position.y = _heave;
    _applyNodeTransform();

    return isSailing && distanceToDestination <= dockingRadius;
  }

  void _applyNodeTransform() {
    node.position = _position;
    node.scale = vm.Vector3.all(_vesselScale);
    final qYaw = vm.Quaternion.axisAngle(vm.Vector3(0.0, 1.0, 0.0), _heading);
    final qPitch = vm.Quaternion.axisAngle(vm.Vector3(1.0, 0.0, 0.0), -_pitch);
    final qRoll = vm.Quaternion.axisAngle(vm.Vector3(0.0, 0.0, 1.0), _roll);
    node.rotation = qYaw * qPitch * qRoll;
  }

  /// Builds the third-person chase/orbit `PerspectiveCamera` trailing the vinta
  /// with 25% horizon-damped pitch/roll coupling so Dash at the helm, the outrigger
  /// hull, and the multicolored sail are framed clearly against the swells.
  PerspectiveCamera buildSailingCamera() {
    const followDistance = 11.8;
    final lookTarget = vm.Vector3(
      _position.x,
      _position.y + 2.55,
      _position.z,
    );

    // Combine boat heading + free-look orbit offset + 25% wave pitch
    final viewYaw = _heading + _lookYawOffset;
    final viewPitch = (_lookPitch + _pitch * 0.25).clamp(-0.80, 0.20);
    final cp = math.cos(viewPitch);
    final forward = vm.Vector3(
      math.sin(viewYaw) * cp,
      math.sin(viewPitch),
      math.cos(viewYaw) * cp,
    );

    final desiredCamPos = lookTarget - forward * followDistance;
    final clampedCamPos = vm.Vector3(
      desiredCamPos.x,
      math.max(desiredCamPos.y, 0.85),
      desiredCamPos.z,
    );

    final s = _boardingLerp * _boardingLerp * (3.0 - 2.0 * _boardingLerp);
    final camPos = _boardingStartEye + (clampedCamPos - _boardingStartEye) * s;

    // Subtle 25% roll coupled into camera up vector
    final dampedRoll = _roll * 0.25;
    final right = vm.Vector3(math.cos(viewYaw), 0.0, -math.sin(viewYaw));
    final up = vm.Vector3(0.0, math.cos(dampedRoll), 0.0) +
        right * math.sin(dampedRoll);

    return PerspectiveCamera(
      position: camPos,
      target: lookTarget,
      up: up.normalized(),
      fovRadiansY: 62.0 * math.pi / 180.0,
    );
  }
}
