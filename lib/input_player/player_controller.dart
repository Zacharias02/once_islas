import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../world/island_terrain.dart';

/// Locomotion state of Dash while exploring the Once Islas archipelago on foot.
enum DashLocomotionState {
  idle,
  walking,
  running,
  jumping,
  landing,
}

/// Grounded third-person character & camera controller built around
/// `flutter_scene`'s `FlyCameraController(moveVertical: false)`, driving the
/// Dash character mesh (`assets/models/dash.glb`), skeletal animations
/// (`Idle`, `Walk`, `Run`, `JumpStart`, `Jump`, `JumpLand`, `Blink`),
/// terrain/jetty height following, shoreline boundary sliding, and an orbiting
/// third-person follow camera.
class PlayerController {
  PlayerController()
      : cameraNode = Node(name: 'player_camera'),
        flyController = FlyCameraController(
          position: vm.Vector3(0.0, 4.15, 7.5),
          yaw: 0.0,
          pitch: -0.22,
          speed: walkSpeed,
          boostMultiplier: runSpeed / walkSpeed,
          lookSensitivity: 0.0042,
          moveVertical: false,
          smoothing: 0.035,
        ) {
    cameraNode.addComponent(flyController);
    _syncEyeHeight(0.0);
  }

  final Node cameraNode;
  final FlyCameraController flyController;
  static const double eyeHeight = 1.72;

  /// Ground walking speed (`m/s`) — relaxed, unhurried island stroll.
  static const double walkSpeed = 2.4;

  /// Ground running / sprinting speed (`m/s`) when holding Shift or Run toggle.
  static const double runSpeed = 5.2;

  /// Initial upward jump velocity (`m/s`) and downward gravity (`m/s²`),
  /// producing a crisp ~1.10m peak jump height over ~0.68s total air time.
  static const double jumpImpulse = 6.2;
  static const double jumpGravity = 18.2;

  /// Third-person camera distance behind Dash (meters).
  static const double cameraDistance = 2.65;

  /// Height above Dash's feet that the third-person camera looks at (meters).
  static const double cameraLookHeight = 0.78;

  /// Uniform scale applied to `dash.glb` while walking on foot (~0.82m tall).
  static const double dashScale = 0.28;

  /// Larger scale applied to `dash.glb` while riding at the front of the vinta
  /// so Dash stands out prominently on the bow deck (~1.64m tall on the 1.85x boat).
  static const double dashBoatScale = 0.56;

  Node? characterNode;
  AnimationClip? _idleClip;
  AnimationClip? _walkClip;
  AnimationClip? _runClip;
  AnimationClip? _jumpStartClip;
  AnimationClip? _jumpClip;
  AnimationClip? _jumpLandClip;
  AnimationClip? _blinkClip;

  double _walkPhase = 0.0;
  double _currentBob = 0.0;

  /// Low-pass-filtered feet height used as the camera focus (null until first update).
  double? _cameraFeetY;

  /// Dash's current facing yaw in world space.
  /// In `flutter_scene`, imported glTF models face `(0, 0, -1)` (`-Z`) at `yaw = 0.0`.
  double _facingYaw = 0.0;

  /// Smoothed terrain slope normal under Dash's feet for natural slope alignment.
  vm.Vector3 _smoothedGroundNormal = vm.Vector3(0.0, 1.0, 0.0);

  /// Smoothed horizontal movement speed (`m/s`) used for animation blending.
  double _smoothedSpeed = 0.0;
  double get currentSpeed => _smoothedSpeed;

  /// Direction Dash's body is facing (radians, same convention as `teleportTo`).
  double get facingYaw => _facingYaw;

  /// Vertical jump state above the terrain surface.
  bool _isAirborne = false;
  bool get isJumping => _isAirborne;
  double _jumpHeightOffset = 0.0;
  double _jumpVelocityY = 0.0;
  double _airborneTime = 0.0;
  double _landRecoveryTimer = 0.0;

  /// Persistent Run/Walk mode toggle (can be toggled via UI button or `R` / `CapsLock`),
  /// plus momentary Shift key or touch Run hold.
  bool _runModeToggled = false;
  bool get isRunModeToggled => _runModeToggled;
  bool _shiftHeld = false;
  bool _touchRunHeld = false;

  /// True whenever Dash is set to Run (either via Shift hold, Touch Run hold, or Run toggle).
  bool get isRunActive => _runModeToggled || _shiftHeld || _touchRunHeld;

  /// Current high-level locomotion state for HUD and animation inspection.
  DashLocomotionState get locomotionState {
    if (_isAirborne) return DashLocomotionState.jumping;
    if (_landRecoveryTimer > 0.05 && _smoothedSpeed < 0.30) {
      return DashLocomotionState.landing;
    }
    if (_smoothedSpeed > 3.6 || (isRunActive && _smoothedSpeed > 0.8)) {
      return DashLocomotionState.running;
    }
    if (_smoothedSpeed > 0.12) {
      return DashLocomotionState.walking;
    }
    return DashLocomotionState.idle;
  }

  /// Optional callback invoked each time Dash's left (`isLeft == true`) or right
  /// (`isLeft == false`) foot plants on the ground while walking, running, or landing.
  void Function({
    required double footX,
    required double footY,
    required double footZ,
    required double yaw,
    required bool isLeft,
    required vm.Vector3 groundNormal,
  })? onFootstep;

  int _lastFootstepHalfCycle = 0;

  final Set<LogicalKeyboardKey> _arrowKeys = <LogicalKeyboardKey>{};
  vm.Vector2 _touchMoveVector = vm.Vector2.zero();

  /// Current player pivot / eye height in world space.
  vm.Vector3 get eyePosition =>
      flyController.position +
      vm.Vector3(0.0, _currentBob + _jumpHeightOffset, 0.0);

  /// Current player feet `(x, z)` on the ground plane.
  vm.Vector2 get groundXZ {
    final p = flyController.position;
    return vm.Vector2(p.x, p.z);
  }

  /// Current ground elevation under Dash's feet.
  double get groundY => (flyController.position.y - eyeHeight);

  /// Pushes Dash by `(dx, dz)` on the ground plane (e.g. out of a boat hull).
  void pushOut(double dx, double dz) {
    final p = flyController.position;
    flyController.position = vm.Vector3(p.x + dx, p.y, p.z + dz);
  }

  /// Current world Y of Dash's feet (including jump elevation).
  double get feetWorldY => groundY + _jumpHeightOffset;

  /// Attaches the loaded `dash.glb` node and binds its skeletal animation clips
  /// (`Idle`, `Walk`, `Run`, `JumpStart`, `Jump`, `JumpLand`, and `Blink`).
  void attachCharacterNode(Node node) {
    characterNode = node
      ..name = 'dash_character'
      ..scale = vm.Vector3.all(dashScale);

    final idleAnim =
        node.findAnimationByName('Idle') ?? node.findAnimationByName('Default');
    final walkAnim = node.findAnimationByName('Walk');
    final runAnim = node.findAnimationByName('Run');
    final jumpStartAnim = node.findAnimationByName('JumpStart');
    final jumpAnim = node.findAnimationByName('Jump');
    final jumpLandAnim = node.findAnimationByName('JumpLand');
    final blinkAnim = node.findAnimationByName('Blink');

    if (idleAnim != null) {
      _idleClip = node.createAnimationClip(idleAnim)
        ..loop = true
        ..weight = 1.0
        ..play();
    }
    if (walkAnim != null) {
      _walkClip = node.createAnimationClip(walkAnim)
        ..loop = true
        ..weight = 0.0
        ..play();
    }
    if (runAnim != null) {
      _runClip = node.createAnimationClip(runAnim)
        ..loop = true
        ..weight = 0.0
        ..play();
    }
    if (jumpStartAnim != null) {
      _jumpStartClip = node.createAnimationClip(jumpStartAnim)
        ..loop = false
        .. playbackTimeScale = 1.75
        ..weight = 0.0;
    }
    if (jumpAnim != null) {
      _jumpClip = node.createAnimationClip(jumpAnim)
        ..loop = true
        ..playbackTimeScale = 1.25
        ..weight = 0.0
        ..play();
    }
    if (jumpLandAnim != null) {
      _jumpLandClip = node.createAnimationClip(jumpLandAnim)
        ..loop = false
        ..playbackTimeScale = 1.45
        ..weight = 0.0;
    }
    if (blinkAnim != null) {
      _blinkClip = node.createAnimationClip(blinkAnim)
        ..loop = true
        ..weight = 0.22
        ..play();
    }

    _syncCharacterTransform();
  }

  /// Resets the player to the spawn point on Island A looking north toward the
  /// nipa hut, palms, wooden jetty, moored vinta, and distant second islet.
  void resetToSpawn() {
    teleportTo(0.0, 7.5, facingYaw: 0.0);
  }

  /// Teleports Dash to walkable coordinates `(x, z)` on any island, sandbar, or rock shelf.
  void teleportTo(double x, double z, {double facingYaw = 0.0}) {
    flyController.releaseInput();
    _arrowKeys.clear();
    _touchMoveVector.setZero();
    _shiftHeld = false;
    _touchRunHeld = false;
    _isAirborne = false;
    _jumpHeightOffset = 0.0;
    _jumpVelocityY = 0.0;
    _airborneTime = 0.0;
    _landRecoveryTimer = 0.0;
    final safeXZ = IslandTerrain.resolveObstacleCollisions(vm.Vector2(x, z));
    final surfaceY = IslandTerrain.sampleWalkableSurfaceHeight(
      safeXZ.x,
      safeXZ.y,
    );
    flyController.position = vm.Vector3(safeXZ.x, surfaceY + eyeHeight, safeXZ.y);
    _walkPhase = 0.0;
    _lastFootstepHalfCycle = 0;
    _currentBob = 0.0;
    _facingYaw = facingYaw;
    _smoothedSpeed = 0.0;
    _smoothedGroundNormal = IslandTerrain.sampleRenderedTriangleNormal(
      safeXZ.x,
      safeXZ.y,
    );
    _syncCharacterTransform();
    _updateAnimationWeights(0.0, 0.0);
  }

  /// Triggers a vertical jump with `JumpStart` -> `Jump` -> `JumpLand` GLB animations.
  bool triggerJump() {
    if (_isAirborne) return false;
    _isAirborne = true;
    _jumpHeightOffset = 0.0;
    _jumpVelocityY = jumpImpulse;
    _airborneTime = 0.0;
    _landRecoveryTimer = 0.0;

    // Emit a two-footed takeoff stamp on sand or shallow shore water
    _emitBothFeetStep();

    _jumpStartClip?.replay();
    _jumpClip?.replay();
    return true;
  }

  /// Toggles persistent Walk <-> Run mode (`R` key or HUD Walk/Run button).
  void toggleRunMode() {
    _runModeToggled = !_runModeToggled;
    _syncInputToFlyController();
  }

  /// Sets persistent Walk/Run mode explicitly.
  void setRunMode(bool enabled) {
    _runModeToggled = enabled;
    _syncInputToFlyController();
  }

  /// Sets momentary Run button hold state for touch/mouse controls.
  void setTouchRunHold(bool held) {
    _touchRunHeld = held;
    _syncInputToFlyController();
  }

  /// Forwards keyboard events (WASD, Arrow keys, Space to Jump, Shift/R to Run) to movement controller.
  bool handleKeyEvent(KeyEvent event) {
    final key = event.logicalKey;

    // Jump on Spacebar
    if (key == LogicalKeyboardKey.space) {
      if (event is KeyDownEvent) {
        triggerJump();
      }
      return true;
    }

    // Toggle Walk / Run mode on R or CapsLock
    if (key == LogicalKeyboardKey.keyR ||
        key == LogicalKeyboardKey.capsLock) {
      if (event is KeyDownEvent) {
        toggleRunMode();
      }
      return true;
    }

    // Track Shift hold for momentary sprint
    if (key == LogicalKeyboardKey.shiftLeft ||
        key == LogicalKeyboardKey.shiftRight) {
      if (event is KeyDownEvent || event is KeyRepeatEvent) {
        _shiftHeld = true;
      } else if (event is KeyUpEvent) {
        _shiftHeld = false;
      }
      _syncInputToFlyController();
      return flyController.handleKeyEvent(event);
    }

    if (key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight) {
      if (event is KeyDownEvent || event is KeyRepeatEvent) {
        _arrowKeys.add(key);
      } else if (event is KeyUpEvent) {
        _arrowKeys.remove(key);
      }
      _syncInputToFlyController();
      return true;
    }

    final handled = flyController.handleKeyEvent(event);
    if (handled) {
      _syncInputToFlyController();
    }
    return handled;
  }

  void _syncInputToFlyController() {
    var x = _touchMoveVector.x;
    var y = _touchMoveVector.y;
    if (_arrowKeys.contains(LogicalKeyboardKey.arrowUp)) y += 1.0;
    if (_arrowKeys.contains(LogicalKeyboardKey.arrowDown)) y -= 1.0;
    if (_arrowKeys.contains(LogicalKeyboardKey.arrowRight)) x += 1.0;
    if (_arrowKeys.contains(LogicalKeyboardKey.arrowLeft)) x -= 1.0;
    flyController.setMoveInput(
      vm.Vector2(x.clamp(-1.0, 1.0), y.clamp(-1.0, 1.0)),
      boost: isRunActive,
    );
  }

  /// Forwards pointer drag deltas to `FlyCameraController.look`.
  void look(Offset delta) => flyController.look(delta);

  /// Sets virtual joystick movement vector `(-1..1, -1..1)` for mobile/touch.
  void setTouchMove(vm.Vector2 move) {
    _touchMoveVector = move.clone();
    _syncInputToFlyController();
  }

  void _emitFootstepSide(bool isLeft, vm.Vector2 xz) {
    final stepCb = onFootstep;
    if (stepCb == null) return;
    final sideOffset = isLeft ? -0.105 : 0.105;
    final rightX = math.cos(_facingYaw);
    final rightZ = -math.sin(_facingYaw);
    final fx = xz.x + rightX * sideOffset;
    final fz = xz.y + rightZ * sideOffset;
    final fy = IslandTerrain.sampleRenderedTriangleHeight(fx, fz);
    final fn = IslandTerrain.sampleRenderedTriangleNormal(fx, fz);
    stepCb(
      footX: fx,
      footY: fy,
      footZ: fz,
      yaw: _facingYaw,
      isLeft: isLeft,
      groundNormal: fn,
    );
  }

  void _emitBothFeetStep([vm.Vector2? atXZ]) {
    final xz = atXZ ?? groundXZ;
    _emitFootstepSide(true, xz);
    _emitFootstepSide(false, xz);
  }

  /// Advances third-person movement & jumping physics by `dt` seconds, clamps
  /// to walkable island/jetty, rotates Dash toward movement, and blends
  /// `Idle`, `Walk`, `Run`, `JumpStart`, `Jump`, and `JumpLand` GLB animations.
  void update(double dt) {
    final prevPos = flyController.position;
    final prevXZ = vm.Vector2(prevPos.x, prevPos.z);

    // Ensure boost flag stays synced when run mode is toggled on
    _syncInputToFlyController();
    flyController.update(dt);

    final rawPos = flyController.position;
    final rawXZ = vm.Vector2(rawPos.x, rawPos.z);
    final clampedXZ = IslandTerrain.clampWalkableMove(prevXZ, rawXZ);

    final moveDelta = clampedXZ - prevXZ;
    final movedDist = moveDelta.length;
    final instantSpeed = (dt > 1e-5) ? (movedDist / dt) : 0.0;
    _smoothedSpeed +=
        (instantSpeed - _smoothedSpeed) * math.min(1.0, dt * 12.0);

    if (movedDist > 1e-4 && dt > 1e-5) {
      final strideFreq = isRunActive ? 4.4 : 3.8;
      _walkPhase += movedDist * strideFreq;
      _currentBob = _isAirborne
          ? 0.0
          : (math.sin(_walkPhase).abs() * (isRunActive ? 0.032 : 0.022));

      // In flutter_scene, imported glTF models face (0, 0, -1) at yaw = 0.
      // Rotating (0, 0, -1) by _facingYaw around +Y yields (-sin(yaw), 0, -cos(yaw)).
      // Therefore, to face the movement direction (moveDelta.x, moveDelta.y):
      // targetYaw = atan2(-moveDelta.x, -moveDelta.y).
      final targetYaw = math.atan2(-moveDelta.x, -moveDelta.y);
      _facingYaw = _lerpAngle(_facingYaw, targetYaw, math.min(1.0, dt * 14.0));
    } else {
      _currentBob *= math.exp(-dt * 10.0);
    }

    // Update vertical jump kinematics & landing detection
    if (_isAirborne) {
      _airborneTime += dt;
      _jumpHeightOffset += _jumpVelocityY * dt;
      _jumpVelocityY -= jumpGravity * dt;
      if (_jumpHeightOffset <= 0.0 && _jumpVelocityY <= 0.0) {
        _jumpHeightOffset = 0.0;
        _jumpVelocityY = 0.0;
        _isAirborne = false;
        _landRecoveryTimer = 0.34;
        _jumpLandClip?.replay();
        // Stamp both feet on touchdown (leaves twin footprints on sand or double splash/ripple in water!)
        _emitBothFeetStep(clampedXZ);
      }
    } else if (_landRecoveryTimer > 0.0) {
      _landRecoveryTimer = math.max(0.0, _landRecoveryTimer - dt);
    }

    final surfaceY = IslandTerrain.sampleWalkableSurfaceHeight(
      clampedXZ.x,
      clampedXZ.y,
    );
    final targetEyeY = surfaceY + eyeHeight;
    // Never lag below the surface when walking uphill (prevents feet from sinking into slopes!)
    final smoothY = (targetEyeY >= prevPos.y)
        ? targetEyeY
        : (prevPos.y + (targetEyeY - prevPos.y) * math.min(1.0, dt * 24.0));

    final rawNormal = IslandTerrain.sampleRenderedTriangleNormal(
      clampedXZ.x,
      clampedXZ.y,
    );
    final normalLerp = math.min(1.0, dt * 16.0);
    _smoothedGroundNormal =
        (_smoothedGroundNormal * (1.0 - normalLerp) + rawNormal * normalLerp)
            .normalized();

    flyController.position = vm.Vector3(clampedXZ.x, smoothY, clampedXZ.y);

    // Low-pass the camera's focus height so terrain bumps and stride
    // bounce never reach the camera. Snap on large jumps (teleports).
    final feetY = smoothY - eyeHeight;
    if (_cameraFeetY == null || (feetY - _cameraFeetY!).abs() > 2.0) {
      _cameraFeetY = feetY;
    } else {
      _cameraFeetY =
          _cameraFeetY! + (feetY - _cameraFeetY!) * math.min(1.0, dt * 5.0);
    }
    _syncCharacterTransform();
    _updateAnimationWeights(_smoothedSpeed, dt);

    // Emit alternating Left / Right footstep events as Dash walks or runs on the ground
    if (!_isAirborne && movedDist > 1e-4) {
      final stepInterval = isRunActive ? (math.pi * 0.62) : (math.pi * 0.72);
      final halfCycle = (_walkPhase / stepInterval).floor();
      if (halfCycle > _lastFootstepHalfCycle) {
        _lastFootstepHalfCycle = halfCycle;
        final isLeft = (halfCycle % 2 == 1);
        _emitFootstepSide(isLeft, clampedXZ);
      }
    }
  }

  /// Places Dash aboard the front bow deck of the vinta while sailing,
  /// scaling Dash up to `dashBoatScale` (and restoring `dashScale` when walking).
  void syncAboardVinta({
    required vm.Vector3 deckWorldPosition,
    required vm.Quaternion deckWorldRotation,
  }) {
    final node = characterNode;
    if (node == null) return;
    _isAirborne = false;
    _jumpHeightOffset = 0.0;
    _jumpVelocityY = 0.0;
    _landRecoveryTimer = 0.0;
    node
      ..position = deckWorldPosition
      ..rotation = deckWorldRotation
      ..scale = vm.Vector3.all(dashBoatScale);
    _updateAnimationWeights(0.0, 0.016);
  }

  void _syncCharacterTransform() {
    final node = characterNode;
    if (node == null) return;
    final p = flyController.position;
    final feetY = (p.y - eyeHeight) + _jumpHeightOffset;

    // Align Dash's up-vector partially with the terrain slope normal when grounded
    // (while airborne, gradually level out upright in mid-air)
    final up = vm.Vector3(0.0, 1.0, 0.0);
    final slopeInfluence = _isAirborne ? 0.20 : 0.65;
    final slopeUp =
        (up * (1.0 - slopeInfluence) + _smoothedGroundNormal * slopeInfluence)
            .normalized();
    final tiltAxis = up.cross(slopeUp);
    vm.Quaternion qSlope = vm.Quaternion.identity();
    if (tiltAxis.length2 > 1e-6) {
      final tiltAngle = math
          .acos(up.dot(slopeUp).clamp(-1.0, 1.0))
          .clamp(-0.34, 0.34);
      qSlope = vm.Quaternion.axisAngle(tiltAxis.normalized(), tiltAngle);
    }
    final qYaw = vm.Quaternion.axisAngle(up, _facingYaw);

    node
      ..position = vm.Vector3(p.x, feetY, p.z)
      ..rotation = qSlope * qYaw
      ..scale = vm.Vector3.all(dashScale);
  }

  void _updateAnimationWeights(double speed, double dt) {
    final idle = _idleClip;
    final walk = _walkClip;
    final run = _runClip;
    final jumpStart = _jumpStartClip;
    final jumpLoop = _jumpClip;
    final jumpLand = _jumpLandClip;
    if (idle == null && walk == null && run == null) return;

    // 1. Ground locomotion target weights (Idle <-> Walk <-> Run)
    double groundIdle = 1.0;
    double groundWalk = 0.0;
    double groundRun = 0.0;

    if (speed > 0.10) {
      final walkFactor = ((speed - 0.10) / 0.9).clamp(0.0, 1.0);
      // Transition cleanly into `Run` animation when sprinting (> 3.1 m/s) or holding Run
      final runThreshold = isRunActive ? 2.2 : 3.2;
      final runFactor = ((speed - runThreshold) / 1.8).clamp(0.0, 1.0);
      groundIdle = 1.0 - walkFactor;
      groundWalk = walkFactor * (1.0 - runFactor);
      groundRun = runFactor;
    }

    // 2. Jump lifecycle target weights (`JumpStart` -> `Jump` -> `JumpLand`)
    double targetJumpStart = 0.0;
    double targetJumpLoop = 0.0;
    double targetJumpLand = 0.0;

    if (_isAirborne) {
      // First ~0.18s of takeoff blends `JumpStart` into `Jump`
      final takeoffBlend = (_airborneTime / 0.18).clamp(0.0, 1.0);
      targetJumpStart = 1.0 - takeoffBlend;
      targetJumpLoop = takeoffBlend;
    } else if (_landRecoveryTimer > 0.0) {
      // On touchdown, play `JumpLand` and fade out faster if Dash keeps running/walking
      final moveCancel = (speed / 5.5).clamp(0.0, 0.65);
      targetJumpLand =
          ((_landRecoveryTimer / 0.34).clamp(0.0, 1.0)) * (1.0 - moveCancel);
    }

    final airOverride =
        (targetJumpStart + targetJumpLoop + targetJumpLand).clamp(0.0, 1.0);
    final groundScale = 1.0 - airOverride;

    final targetIdle = groundIdle * groundScale;
    final targetWalk = groundWalk * groundScale;
    final targetRun = groundRun * groundScale;

    final locoRate = dt > 0.0 ? math.min(1.0, dt * 12.0) : 1.0;
    final jumpRate = dt > 0.0 ? math.min(1.0, dt * 20.0) : 1.0;

    if (idle != null) {
      idle.weight = idle.weight + (targetIdle - idle.weight) * locoRate;
    }
    if (walk != null) {
      walk.weight = walk.weight + (targetWalk - walk.weight) * locoRate;
      walk.playbackTimeScale = (speed / 2.55).clamp(0.65, 1.05);
    }
    if (run != null) {
      run.weight = run.weight + (targetRun - run.weight) * locoRate;
      run.playbackTimeScale = (speed / 6.0).clamp(0.88, 1.35);
    }
    if (jumpStart != null) {
      jumpStart.weight =
          jumpStart.weight + (targetJumpStart - jumpStart.weight) * jumpRate;
    }
    if (jumpLoop != null) {
      jumpLoop.weight =
          jumpLoop.weight + (targetJumpLoop - jumpLoop.weight) * jumpRate;
    }
    if (jumpLand != null) {
      jumpLand.weight =
          jumpLand.weight + (targetJumpLand - jumpLand.weight) * jumpRate;
    }
    if (_blinkClip != null) {
      _blinkClip!.weight = 0.22;
    }
  }

  static double _lerpAngle(double current, double target, double t) {
    var diff = (target - current) % (2.0 * math.pi);
    if (diff > math.pi) diff -= 2.0 * math.pi;
    if (diff < -math.pi) diff += 2.0 * math.pi;
    return current + diff * t;
  }

  void _syncEyeHeight(double dt) {
    final p = flyController.position;
    final surfaceY = IslandTerrain.sampleWalkableSurfaceHeight(p.x, p.z);
    flyController.position = vm.Vector3(p.x, surfaceY + eyeHeight, p.z);
  }

  /// Current world-space position of the third-person camera.
  vm.Vector3 get thirdPersonCameraPosition {
    final lookTarget = _lookTarget;
    final forward = flyController.forward;
    final rawCam = lookTarget - forward * cameraDistance;
    final terrainFloor =
        IslandTerrain.sampleSandHeight(rawCam.x, rawCam.z) + 0.45;
    // Never let the camera sink below a wooden pier deck (it would hide Dash's legs).
    final deckFloor = IslandTerrain.isOnJetty(rawCam.x, rawCam.z)
        ? IslandTerrain.jettyDeckElevation + 0.5
        : 0.0;
    final minCamY = math.max(math.max(0.45, terrainFloor), deckFloor);
    return vm.Vector3(rawCam.x, math.max(rawCam.y, minCamY), rawCam.z);
  }

  vm.Vector3 get _lookTarget {
    final p = flyController.position;
    // Uses the smoothed feet height and no walk-bob so the camera stays steady.
    final feetY = _cameraFeetY ?? (p.y - eyeHeight);
    return vm.Vector3(
      p.x,
      feetY + cameraLookHeight + _jumpHeightOffset * 0.42,
      p.z,
    );
  }

  /// Builds the third-person `PerspectiveCamera` orbiting Dash for `SceneView`.
  PerspectiveCamera buildCamera() {
    final target = _lookTarget;
    final camPos = thirdPersonCameraPosition;
    return PerspectiveCamera(
      position: camPos,
      target: target,
      fovRadiansY: 60.0 * math.pi / 180.0,
    );
  }
}
