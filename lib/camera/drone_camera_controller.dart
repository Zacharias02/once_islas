import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../world/island_terrain.dart';

/// Operating sub-mode of the Once Islas aerial drone camera.
enum DroneFlightMode {
  /// Autonomous cinematic spline tour gliding through all 11 islands of Once Islas,
  /// sweeping over crescent sandbars, turquoise lagoons, sea cliffs, and vinta fleets.
  cinematicAutoTour,

  /// Manual 6-DOF quadcopter flight (`WASD`/Arrows: horizontal flight,
  /// `Space`/`Up` & `C`/`Q`: ascend/descend, `Shift`: turbo boost, Drag: gimbal look).
  freeFlight,
}

/// Aerial drone camera controller for exploring the entire 11-island Once Islas
/// archipelago from above. Supports both an autonomous **Cinematic 11-Islands
/// Auto-Tour** (smooth Catmull-Rom flight path with gimbal target tracking and
/// subtle banking roll) and **Manual 6-DOF Free-Flight**.
class DroneCameraController {
  DroneCameraController() {
    _buildTourWaypoints();
  }

  /// Waypoints around all 11 Once Islas islands (`pos`: drone position, `look`: gimbal look target, `isla`: highlighted island).
  final List<({vm.Vector3 pos, vm.Vector3 look, OnceIslaInfo isla})>
  _waypoints = <({vm.Vector3 pos, vm.Vector3 look, OnceIslaInfo isla})>[];

  DroneFlightMode _mode = DroneFlightMode.cinematicAutoTour;
  DroneFlightMode get mode => _mode;
  bool get isAutoTour => _mode == DroneFlightMode.cinematicAutoTour;

  /// Continuous tour spline parameter `0.0 .. _waypoints.length`.
  double _tourParam = 0.0;

  /// Tour cruise speed in waypoints per second (~6.5 seconds per island leg).
  double _tourSpeed = 0.145;
  double get tourSpeedMultiplier => _tourSpeed / 0.145;

  /// Gimbal user yaw/pitch offset applied on top of auto-tour look direction
  /// when the user drags the mouse during the cinematic tour.
  double _autoGimbalYawOffset = 0.0;
  double _autoGimbalPitchOffset = 0.0;

  /// Manual free-flight state
  vm.Vector3 _position = vm.Vector3(0.0, 24.0, 32.0);
  vm.Vector3 get position => _position.clone();

  vm.Vector3 _lookTarget = vm.Vector3(0.0, 2.0, 0.0);
  vm.Vector3 get lookTarget => _lookTarget.clone();

  vm.Vector3 _velocity = vm.Vector3.zero();
  double get speedMetersPerSecond => _velocity.length;

  double _yaw = 0.0;
  double _yawGoal = 0.0;
  double _pitch = -0.32;
  double _pitchGoal = -0.32;

  static const double freeFlightBaseSpeed = 38.0;
  static const double freeFlightTurboMultiplier = 2.4;
  static const double lookSensitivity = 0.0042;

  final Set<LogicalKeyboardKey> _heldKeys = <LogicalKeyboardKey>{};
  vm.Vector2 _touchMove = vm.Vector2.zero();
  double _touchVertical = 0.0;

  /// Currently featured island along the drone tour or nearest to the drone.
  OnceIslaInfo _activeIsla = IslandTerrain.islas.first;
  OnceIslaInfo get activeIsla => _activeIsla;

  /// Current drone altitude above sea level (meters).
  double get altitudeMeters => _position.y;

  /// Current drone pitch angle in degrees (`-90°` straight down to `+90°` straight up).
  double get pitchDegrees {
    final dir = (_lookTarget - _position);
    if (dir.length2 < 1e-6) return 0.0;
    dir.normalize();
    return math.asin(dir.y.clamp(-1.0, 1.0)) * 180.0 / math.pi;
  }

  /// Simulated drone banking roll angle in degrees based on lateral turn rate.
  double _bankRollDegrees = 0.0;
  double get bankRollDegrees => _bankRollDegrees;

  /// Current compass heading in degrees (`0°` = North `-Z`, `90°` = East `+X`, `180°` = South `+Z`, `270°` = West `-X`).
  double get compassDegrees {
    final dir = (_lookTarget - _position);
    final deg = (math.atan2(dir.x, -dir.z) * 180.0 / math.pi) % 360.0;
    return deg < 0 ? deg + 360.0 : deg;
  }

  /// Current drone heading in radians for the radar minimap.
  double get headingRadians {
    final dir = _lookTarget - _position;
    return math.atan2(dir.x, dir.z);
  }

  void _buildTourWaypoints() {
    _waypoints.clear();
    // Build a continuous 22-node aerial tour (2 scenic vantage points per island:
    // an incoming lagoon/sandbar sweep and a panoramic ridge/cliff orbit)
    // across all 11 islands of Once Islas.
    for (var i = 0; i < IslandTerrain.islas.length; i++) {
      final isla = IslandTerrain.islas[i];
      final nextIsla =
          IslandTerrain.islas[(i + 1) % IslandTerrain.islas.length];

      final r = isla.maxRadius;
      final approachAlt = (18.0 + isla.peakHeight * 1.15).clamp(20.0, 38.0);
      final panoramicAlt = (28.0 + isla.peakHeight * 1.45).clamp(30.0, 54.0);

      // Vantage A: Low-altitude sweeping fly-in over the island's landing sandbar / cove
      final dxLand = isla.landingX - isla.centerX;
      final dzLand = isla.landingZ - isla.centerZ;
      final landLen = math.max(1.0, math.sqrt(dxLand * dxLand + dzLand * dzLand));
      final dirX = dxLand / landLen;
      final dirZ = dzLand / landLen;
      final perpX = -dirZ;
      final perpZ = dirX;

      final posA = vm.Vector3(
        isla.landingX + dirX * (r * 0.42) + perpX * (r * 0.35),
        approachAlt,
        isla.landingZ + dirZ * (r * 0.42) + perpZ * (r * 0.35),
      );
      final lookA = vm.Vector3(
        isla.centerX,
        isla.peakHeight * 0.45 + 1.5,
        isla.centerZ,
      );
      _waypoints.add((pos: posA, look: lookA, isla: isla));

      // Vantage B: High-altitude cinematic arc overlooking the island crest toward the next island
      final toNextX = nextIsla.centerX - isla.centerX;
      final toNextZ = nextIsla.centerZ - isla.centerZ;
      final toNextLen = math.max(
        1.0,
        math.sqrt(toNextX * toNextX + toNextZ * toNextZ),
      );
      final nx = toNextX / toNextLen;
      final nz = toNextZ / toNextLen;

      final posB = vm.Vector3(
        isla.centerX - nx * (r * 0.25) - perpX * (r * 0.65),
        panoramicAlt,
        isla.centerZ - nz * (r * 0.25) - perpZ * (r * 0.65),
      );
      final lookB = vm.Vector3(
        isla.centerX + nx * (r * 0.45),
        isla.peakHeight * 0.35 + 1.0,
        isla.centerZ + nz * (r * 0.45),
      );
      _waypoints.add((pos: posB, look: lookB, isla: isla));
    }
  }

  /// Launches the drone smoothly from `startCameraPos` looking at `startLookTarget`,
  /// snapping the auto-tour spline to the nearest island waypoint.
  void activate({
    required vm.Vector3 startCameraPos,
    required vm.Vector3 startLookTarget,
    required OnceIslaInfo currentIsla,
  }) {
    _heldKeys.clear();
    _touchMove.setZero();
    _touchVertical = 0.0;
    _autoGimbalYawOffset = 0.0;
    _autoGimbalPitchOffset = 0.0;

    // Find the waypoint corresponding to currentIsla
    var bestIdx = 0;
    for (var i = 0; i < _waypoints.length; i++) {
      if (_waypoints[i].isla.id == currentIsla.id) {
        bestIdx = i;
        break;
      }
    }
    _tourParam = bestIdx.toDouble();
    _activeIsla = currentIsla;
    _mode = DroneFlightMode.cinematicAutoTour;

    // Seed initial position slightly elevated above the starting camera so the
    // transition into the aerial spline is immediate and smooth
    _position = vm.Vector3(
      startCameraPos.x,
      math.max(startCameraPos.y + 12.0, 22.0),
      startCameraPos.z,
    );
    _lookTarget = startLookTarget.clone();
    _syncYawPitchFromLook();
  }

  void releaseInput() {
    _heldKeys.clear();
    _touchMove.setZero();
    _touchVertical = 0.0;
  }

  /// Switches between Autonomous 11-Islands Cinematic Tour and Manual 6-DOF Free-Flight.
  void toggleFlightMode() {
    if (_mode == DroneFlightMode.cinematicAutoTour) {
      _mode = DroneFlightMode.freeFlight;
      _syncYawPitchFromLook();
    } else {
      _mode = DroneFlightMode.cinematicAutoTour;
      _autoGimbalYawOffset = 0.0;
      _autoGimbalPitchOffset = 0.0;
      // Snap tour parameter to the closest waypoint to current position
      var bestIdx = 0;
      var bestDist2 = double.infinity;
      for (var i = 0; i < _waypoints.length; i++) {
        final d2 = (_waypoints[i].pos - _position).length2;
        if (d2 < bestDist2) {
          bestDist2 = d2;
          bestIdx = i;
        }
      }
      _tourParam = bestIdx.toDouble();
    }
  }

  void setFlightMode(DroneFlightMode newMode) {
    if (_mode != newMode) {
      toggleFlightMode();
    }
  }

  /// Jumps the drone tour directly to a specific island (`1..11`), or next/previous island.
  void flyToIsla(OnceIslaInfo isla) {
    for (var i = 0; i < _waypoints.length; i++) {
      if (_waypoints[i].isla.id == isla.id) {
        _tourParam = i.toDouble();
        _activeIsla = isla;
        _autoGimbalYawOffset = 0.0;
        _autoGimbalPitchOffset = 0.0;
        if (_mode == DroneFlightMode.freeFlight) {
          _position = _waypoints[i].pos.clone();
          _lookTarget = _waypoints[i].look.clone();
          _syncYawPitchFromLook();
        }
        return;
      }
    }
  }

  /// Skips to the next island in the 11-island aerial tour.
  void skipToNextIsla() {
    final nextId = (_activeIsla.id % IslandTerrain.islas.length) + 1;
    final nextIsla = IslandTerrain.islas.firstWhere((e) => e.id == nextId);
    flyToIsla(nextIsla);
  }

  /// Skips to the previous island in the 11-island aerial tour.
  void skipToPreviousIsla() {
    final prevId =
        ((_activeIsla.id - 2 + IslandTerrain.islas.length) %
            IslandTerrain.islas.length) +
        1;
    final prevIsla = IslandTerrain.islas.firstWhere((e) => e.id == prevId);
    flyToIsla(prevIsla);
  }

  /// Cycles drone tour speed (`1x` -> `2x` -> `3.5x` -> `1x`).
  void cycleTourSpeed() {
    final mult = tourSpeedMultiplier;
    if (mult < 1.5) {
      _tourSpeed = 0.145 * 2.0;
    } else if (mult < 2.8) {
      _tourSpeed = 0.145 * 3.5;
    } else {
      _tourSpeed = 0.145;
    }
  }

  void _syncYawPitchFromLook() {
    final dir = (_lookTarget - _position);
    if (dir.length2 < 1e-6) return;
    dir.normalize();
    _pitch = math.asin(dir.y.clamp(-0.98, 0.98));
    _pitchGoal = _pitch;
    _yaw = math.atan2(-dir.x, -dir.z);
    _yawGoal = _yaw;
  }

  static final Set<LogicalKeyboardKey> _flightKeys = <LogicalKeyboardKey>{
    LogicalKeyboardKey.keyW,
    LogicalKeyboardKey.keyA,
    LogicalKeyboardKey.keyS,
    LogicalKeyboardKey.keyD,
    LogicalKeyboardKey.arrowUp,
    LogicalKeyboardKey.arrowDown,
    LogicalKeyboardKey.arrowLeft,
    LogicalKeyboardKey.arrowRight,
    LogicalKeyboardKey.space,
    LogicalKeyboardKey.keyQ,
    LogicalKeyboardKey.keyC,
    LogicalKeyboardKey.shiftLeft,
    LogicalKeyboardKey.shiftRight,
  };

  /// Handles keyboard input while in Drone Mode.
  /// Pressing movement keys (`W/A/S/D` or Arrows) automatically engages
  /// manual 6-DOF Free-Flight; `P` toggles Auto-Tour vs Free-Flight;
  /// `[` / `]` or `,` / `.` skips between the 11 islands.
  bool handleKeyEvent(KeyEvent event) {
    final key = event.logicalKey;

    if (event is KeyDownEvent) {
      if (key == LogicalKeyboardKey.keyP) {
        toggleFlightMode();
        return true;
      }
      if (key == LogicalKeyboardKey.bracketRight ||
          key == LogicalKeyboardKey.period) {
        skipToNextIsla();
        return true;
      }
      if (key == LogicalKeyboardKey.bracketLeft ||
          key == LogicalKeyboardKey.comma) {
        skipToPreviousIsla();
        return true;
      }
    }

    if (_flightKeys.contains(key)) {
      if (event is KeyDownEvent || event is KeyRepeatEvent) {
        _heldKeys.add(key);
        // Taking manual stick control switches smoothly into Free-Flight mode
        if (_mode == DroneFlightMode.cinematicAutoTour &&
            key != LogicalKeyboardKey.shiftLeft &&
            key != LogicalKeyboardKey.shiftRight) {
          _mode = DroneFlightMode.freeFlight;
          _syncYawPitchFromLook();
        }
      } else if (event is KeyUpEvent) {
        _heldKeys.remove(key);
      }
      return true;
    }

    return false;
  }

  /// Rotates the drone gimbal camera by pointer drag delta.
  void look(Offset delta) {
    if (_mode == DroneFlightMode.cinematicAutoTour) {
      _autoGimbalYawOffset += delta.dx * lookSensitivity;
      _autoGimbalPitchOffset =
          (_autoGimbalPitchOffset - delta.dy * lookSensitivity).clamp(
            -0.85,
            0.65,
          );
    } else {
      _yawGoal += delta.dx * lookSensitivity;
      _pitchGoal = (_pitchGoal - delta.dy * lookSensitivity).clamp(-1.42, 1.35);
    }
  }

  void setTouchControls(vm.Vector2 move, {double vertical = 0.0}) {
    _touchMove = move.clone();
    _touchVertical = vertical;
    if ((move.length2 > 1e-3 || vertical.abs() > 1e-3) &&
        _mode == DroneFlightMode.cinematicAutoTour) {
      _mode = DroneFlightMode.freeFlight;
      _syncYawPitchFromLook();
    }
  }

  /// Advances the drone camera along either the 11-island Catmull-Rom cinematic
  /// tour spline or 6-DOF manual quadcopter flight.
  void update(double dt) {
    if (dt <= 0.0) return;
    final clampedDt = math.min(dt, 0.05);
    final prevPos = _position.clone();

    if (_mode == DroneFlightMode.cinematicAutoTour && _waypoints.isNotEmpty) {
      final boost = _heldKeys.contains(LogicalKeyboardKey.shiftLeft) ||
              _heldKeys.contains(LogicalKeyboardKey.shiftRight)
          ? 2.2
          : 1.0;
      _tourParam = (_tourParam + _tourSpeed * boost * clampedDt) %
          _waypoints.length;

      final n = _waypoints.length;
      final idx1 = _tourParam.floor() % n;
      final idx0 = (idx1 - 1 + n) % n;
      final idx2 = (idx1 + 1) % n;
      final idx3 = (idx1 + 2) % n;
      final t = _tourParam - _tourParam.floor();

      final splinePos = _catmullRom(
        _waypoints[idx0].pos,
        _waypoints[idx1].pos,
        _waypoints[idx2].pos,
        _waypoints[idx3].pos,
        t,
      );
      final splineLook = _catmullRom(
        _waypoints[idx0].look,
        _waypoints[idx1].look,
        _waypoints[idx2].look,
        _waypoints[idx3].look,
        t,
      );

      // Ensure drone always clears terrain peaks by at least +10m
      final terrainY = IslandTerrain.sampleSandHeight(splinePos.x, splinePos.z);
      final safeY = math.max(splinePos.y, terrainY + 10.5);
      final targetPos = vm.Vector3(splinePos.x, safeY, splinePos.z);

      final posLerp = math.min(1.0, clampedDt * 4.5);
      _position = _position * (1.0 - posLerp) + targetPos * posLerp;

      // Apply optional user gimbal pan offset while gradually recentering
      _autoGimbalYawOffset *= math.exp(-clampedDt * 0.45);
      _autoGimbalPitchOffset *= math.exp(-clampedDt * 0.45);

      var lookDir = splineLook - _position;
      final dist = math.max(1.0, lookDir.length);
      lookDir.normalize();

      if (_autoGimbalYawOffset.abs() > 1e-4 ||
          _autoGimbalPitchOffset.abs() > 1e-4) {
        final baseYaw = math.atan2(-lookDir.x, -lookDir.z) + _autoGimbalYawOffset;
        final basePitch =
            (math.asin(lookDir.y.clamp(-0.98, 0.98)) + _autoGimbalPitchOffset)
                .clamp(-1.35, 1.15);
        final cp = math.cos(basePitch);
        lookDir = vm.Vector3(
          -math.sin(baseYaw) * cp,
          math.sin(basePitch),
          -math.cos(baseYaw) * cp,
        );
      }

      final desiredLook = _position + lookDir * dist;
      final lookLerp = math.min(1.0, clampedDt * 5.5);
      _lookTarget = _lookTarget * (1.0 - lookLerp) + desiredLook * lookLerp;
      _activeIsla = _waypoints[idx1].isla;
    } else {
      // Manual 6-DOF Quadcopter Free-Flight
      final lookLerp = math.min(1.0, clampedDt * 14.0);
      _yaw += (_yawGoal - _yaw) * lookLerp;
      _pitch += (_pitchGoal - _pitch) * lookLerp;

      final cp = math.cos(_pitch);
      final forward3D = vm.Vector3(
        -math.sin(_yaw) * cp,
        math.sin(_pitch),
        -math.cos(_yaw) * cp,
      ).normalized();
      final forwardFlat = vm.Vector3(
        -math.sin(_yaw),
        0.0,
        -math.cos(_yaw),
      ).normalized();
      final rightFlat = vm.Vector3(
        -math.cos(_yaw),
        0.0,
        math.sin(_yaw),
      ).normalized();

      var fwdIn = _touchMove.y;
      var rightIn = _touchMove.x;
      var upIn = _touchVertical;

      if (_heldKeys.contains(LogicalKeyboardKey.keyW) ||
          _heldKeys.contains(LogicalKeyboardKey.arrowUp)) {
        fwdIn += 1.0;
      }
      if (_heldKeys.contains(LogicalKeyboardKey.keyS) ||
          _heldKeys.contains(LogicalKeyboardKey.arrowDown)) {
        fwdIn -= 1.0;
      }
      if (_heldKeys.contains(LogicalKeyboardKey.keyD) ||
          _heldKeys.contains(LogicalKeyboardKey.arrowRight)) {
        rightIn += 1.0;
      }
      if (_heldKeys.contains(LogicalKeyboardKey.keyA) ||
          _heldKeys.contains(LogicalKeyboardKey.arrowLeft)) {
        rightIn -= 1.0;
      }
      if (_heldKeys.contains(LogicalKeyboardKey.space)) {
        upIn += 1.0;
      }
      if (_heldKeys.contains(LogicalKeyboardKey.keyC) ||
          _heldKeys.contains(LogicalKeyboardKey.keyQ)) {
        upIn -= 1.0;
      }

      final boosted = _heldKeys.contains(LogicalKeyboardKey.shiftLeft) ||
          _heldKeys.contains(LogicalKeyboardKey.shiftRight);
      final topSpeed =
          freeFlightBaseSpeed * (boosted ? freeFlightTurboMultiplier : 1.0);

      final moveDir =
          forwardFlat * fwdIn +
          rightFlat * rightIn +
          vm.Vector3(0.0, upIn * 0.78, 0.0);
      if (moveDir.length2 > 1.0) {
        moveDir.normalize();
      }

      final desiredVel = moveDir * topSpeed;
      final velLerp = math.min(1.0, clampedDt * 6.5);
      _velocity = _velocity * (1.0 - velLerp) + desiredVel * velLerp;
      _position += _velocity * clampedDt;

      // Clamp drone within archipelago airspace and above terrain/water
      _position.x = _position.x.clamp(-490.0, 580.0);
      _position.z = _position.z.clamp(-585.0, 130.0);
      final floorY = math.max(
        1.8,
        IslandTerrain.sampleSandHeight(_position.x, _position.z) + 2.2,
      );
      _position.y = _position.y.clamp(floorY, 165.0);

      _lookTarget = _position + forward3D * 40.0;
      _activeIsla = IslandTerrain.findNearestIsla(_position.x, _position.z);
    }

    if (_mode == DroneFlightMode.cinematicAutoTour) {
      _velocity = (_position - prevPos) / clampedDt;
    }

    // Compute subtle drone banking roll angle for the artificial horizon HUD
    final lookDir = (_lookTarget - _position);
    if (lookDir.length2 > 1e-4) {
      final rightHoriz = vm.Vector3(-lookDir.z, 0.0, lookDir.x);
      if (rightHoriz.length2 > 1e-4) {
        rightHoriz.normalize();
        final lateralSpeed = _velocity.dot(rightHoriz);
        final targetRoll = (-lateralSpeed * 0.42).clamp(-16.0, 16.0);
        _bankRollDegrees +=
            (targetRoll - _bankRollDegrees) * math.min(1.0, clampedDt * 5.0);
      }
    }
  }

  static vm.Vector3 _catmullRom(
    vm.Vector3 p0,
    vm.Vector3 p1,
    vm.Vector3 p2,
    vm.Vector3 p3,
    double t,
  ) {
    final t2 = t * t;
    final t3 = t2 * t;
    return (p1 * 2.0 +
            (p2 - p0) * t +
            (p0 * 2.0 - p1 * 5.0 + p2 * 4.0 - p3) * t2 +
            (-p0 + p1 * 3.0 - p2 * 3.0 + p3) * t3) *
        0.5;
  }

  /// Builds the wide-angle aerial drone `PerspectiveCamera` (`66°` FOV).
  PerspectiveCamera buildCamera() {
    return PerspectiveCamera(
      position: _position,
      target: _lookTarget,
      fovRadiansY: 66.0 * math.pi / 180.0,
    );
  }
}
