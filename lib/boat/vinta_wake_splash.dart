import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import 'vinta_controller.dart';

class _SprayParticle {
  final vm.Vector3 position = vm.Vector3.zero();
  final vm.Vector3 velocity = vm.Vector3.zero();
  double age = 99.0;
  double lifetime = 0.55;
  double startSize = 0.35;
  double endSize = 1.15;
  double rotation = 0.0;
  double spin = 0.0;
  double peakAlpha = 0.75;
  bool active = false;
}

/// Translucent GPU-instanced water spray, bow mist & droplet splat emitter built
/// on `flutter_scene`'s native [BillboardGeometry] + [SpriteMaterial] with
/// soft-particle depth fading (`softDepthFade: 0.35`) and a procedural
/// Voronoi/radial water droplet cluster texture (zero hard polygon edges).
class VintaWakeSplashSystem {
  static const int _capacity = 96;

  final List<_SprayParticle> _particles = List<_SprayParticle>.generate(
    _capacity,
    (_) => _SprayParticle(),
  );

  BillboardGeometry? _billboards;
  int _nextIdx = 0;
  double _spawnAccum = 0.0;
  int _rngState = 2026;

  double _nextRand() {
    _rngState = (_rngState * 1664525 + 1013904223) & 0x7fffffff;
    return _rngState / 0x7fffffff;
  }

  /// Initializes the single instanced [BillboardGeometry] + [SpriteMaterial]
  /// node in `scene`.
  void initialize(Scene scene) {
    final sprayTex = _buildSoftSprayDropletTexture();
    final spriteMat = SpriteMaterial(colorTexture: sprayTex)
      ..blendMode = SpriteBlendMode.alpha
      ..softDepthFade = 0.35
      ..cameraNearFade = 0.5
      ..tint = vm.Vector4(1.0, 0.93, 0.84, 1.0);

    final billboards = BillboardGeometry(capacity: _capacity)
      ..facing = BillboardFacing.spherical;
    billboards.commit(0);
    _billboards = billboards;

    final sprayNode = Node(
      name: 'vinta_bow_spray_billboards',
      mesh: Mesh(billboards, spriteMat),
    )
      ..frustumCulled = false
      ..shadowCastingMode = ShadowCastingMode.off;
    scene.add(sprayNode);
  }

  /// Emits and integrates soft translucent water spray droplets and foamy mist
  /// from the vinta's bow stem and bamboo *katig* outrigger tips.
  void update({
    required double dt,
    required double elapsedSeconds,
    required VintaController vinta,
  }) {
    final billboards = _billboards;
    if (billboards == null) return;

    final clampedDt = dt.clamp(0.0, 0.05);
    final boatPos = vinta.position;
    final speed = vinta.speed;
    final heading = vinta.heading;
    final sinH = math.sin(heading);
    final cosH = math.cos(heading);

    final fwdX = sinH;
    final fwdZ = cosH;
    final rightX = cosH;
    final rightZ = -sinH;
    const s = VintaController.vintaScale;

    if (speed > 0.55) {
      final speedFactor = (speed / 7.5).clamp(0.20, 1.55);
      _spawnAccum += clampedDt * (42.0 + 68.0 * speedFactor);
      while (_spawnAccum >= 1.0) {
        _spawnAccum -= 1.0;
        _emitSpray(
          boatPos: boatPos,
          fwdX: fwdX,
          fwdZ: fwdZ,
          rightX: rightX,
          rightZ: rightZ,
          scale: s,
          speed: speed,
          speedFactor: speedFactor,
        );
      }
    }

    var liveCount = 0;
    for (var i = 0; i < _capacity; i++) {
      final p = _particles[i];
      if (!p.active) continue;

      p.age += clampedDt;
      if (p.age >= p.lifetime) {
        p.active = false;
        continue;
      }

      p.position.x += p.velocity.x * clampedDt;
      p.position.y += p.velocity.y * clampedDt;
      p.position.z += p.velocity.z * clampedDt;

      // Gravity + aerodynamic mist drag
      p.velocity.y -= 9.8 * clampedDt;
      p.velocity.x *= (1.0 - 1.4 * clampedDt);
      p.velocity.z *= (1.0 - 1.4 * clampedDt);
      p.rotation += p.spin * clampedDt;

      final lifeT = (p.age / p.lifetime).clamp(0.0, 1.0);
      final size = p.startSize + (p.endSize - p.startSize) * math.sqrt(lifeT);

      // Smooth fade-in over first 15% of life, cubic dissolve to 0 at end
      final fadeIn = (lifeT / 0.15).clamp(0.0, 1.0);
      final fadeOut = (1.0 - lifeT) * (1.0 - lifeT);
      final alpha = (p.peakAlpha * fadeIn * fadeOut).clamp(0.0, 1.0);

      // Warm sunset golden-white highlight on airborne spray
      billboards.setInstance(
        liveCount,
        center: p.position,
        width: size,
        height: size,
        rotation: p.rotation,
        color: vm.Vector4(1.0, 0.94, 0.86, alpha),
        velocity: p.velocity,
      );
      liveCount++;
    }

    billboards.commit(liveCount);
  }

  void _emitSpray({
    required vm.Vector3 boatPos,
    required double fwdX,
    required double fwdZ,
    required double rightX,
    required double rightZ,
    required double scale,
    required double speed,
    required double speedFactor,
  }) {
    final p = _particles[_nextIdx];
    _nextIdx = (_nextIdx + 1) % _capacity;

    final r1 = _nextRand();
    final r2 = _nextRand();
    final r3 = _nextRand();
    final side = (_nextIdx.isEven) ? 1.0 : -1.0;

    // 55% bow wave crest & stem chines, 45% port & starboard katig outrigger floats
    double localX, localZ, outSpeed, upSpeed;
    if (r1 < 0.55) {
      // Bow wave contact zone (local Z in +1.4 .. +3.15)
      final bowFrac = r2;
      localZ = (1.4 + 1.75 * bowFrac) * scale;
      localX = side * (0.25 + 0.48 * (1.0 - bowFrac * 0.7)) * scale;
      outSpeed = (1.4 + 2.2 * r3) * speedFactor;
      upSpeed = (1.6 + 2.4 * r2) * speedFactor;
    } else {
      // Twin bamboo katig outrigger floats slicing the surface (local X = +/-2.15)
      localX = side * (2.12 + (r2 - 0.5) * 0.22) * scale;
      localZ = (0.8 + 1.85 * r3) * scale;
      outSpeed = (0.9 + 1.6 * r2) * speedFactor;
      upSpeed = (1.2 + 1.8 * r3) * speedFactor;
    }

    p.position.setValues(
      boatPos.x + localX * rightX + localZ * fwdX,
      boatPos.y + 0.08,
      boatPos.z + localX * rightZ + localZ * fwdZ,
    );

    final carryFwd = speed * 0.35;
    p.velocity.setValues(
      fwdX * carryFwd + rightX * side * outSpeed + (r1 - 0.5) * 0.7,
      upSpeed,
      fwdZ * carryFwd + rightZ * side * outSpeed + (r2 - 0.5) * 0.7,
    );

    p.age = 0.0;
    p.lifetime = 0.38 + 0.34 * r3;
    p.startSize = (0.28 + 0.22 * r2) * (0.75 + 0.35 * speedFactor);
    p.endSize = p.startSize * (2.1 + 0.8 * r1);
    p.rotation = r1 * math.pi * 2.0;
    p.spin = (r2 - 0.5) * 3.2;
    p.peakAlpha = (0.38 + 0.28 * r3) * math.min(1.0, 0.5 + 0.5 * speedFactor);
    p.active = true;
  }

  /// Generates a 64x64 RGBA8888 soft cellular water-spray & droplet cluster
  /// texture with smooth radial Gaussian falloff to zero alpha at the borders
  /// (so billboard edges are 100% invisible).
  static Texture2D _buildSoftSprayDropletTexture() {
    const size = 64;
    final pixels = Uint8List(size * size * 4);

    // Deterministic droplet cluster centers inside the unit circle
    const droplets = <({double x, double y, double r, double w})>[
      (x: 0.00, y: 0.00, r: 0.52, w: 0.65),
      (x: -0.22, y: 0.16, r: 0.28, w: 0.85),
      (x: 0.24, y: 0.12, r: 0.25, w: 0.80),
      (x: 0.05, y: -0.24, r: 0.30, w: 0.75),
      (x: -0.18, y: -0.18, r: 0.22, w: 0.70),
      (x: 0.16, y: 0.28, r: 0.18, w: 0.90),
      (x: -0.32, y: -0.02, r: 0.16, w: 0.85),
      (x: 0.32, y: -0.14, r: 0.17, w: 0.80),
      (x: -0.06, y: 0.34, r: 0.15, w: 0.85),
    ];

    var out = 0;
    for (var y = 0; y < size; y++) {
      final ny = (y / (size - 1)) * 2.0 - 1.0;
      for (var x = 0; x < size; x++) {
        final nx = (x / (size - 1)) * 2.0 - 1.0;
        final distFromCenter = math.sqrt(nx * nx + ny * ny);

        if (distFromCenter >= 0.98) {
          pixels[out++] = 255;
          pixels[out++] = 255;
          pixels[out++] = 255;
          pixels[out++] = 0;
          continue;
        }

        // Outer circular feathering envelope (guarantees 0 alpha at quad edges)
        final outerEnvelope = math.pow(
          (1.0 - (distFromCenter / 0.98)).clamp(0.0, 1.0),
          1.6,
        );

        // Sum soft Gaussian droplet blobs + cellular foam breakup
        var density = 0.0;
        for (final d in droplets) {
          final dx = nx - d.x;
          final dy = ny - d.y;
          final rNorm = math.sqrt(dx * dx + dy * dy) / d.r;
          if (rNorm < 1.0) {
            final blob = (1.0 - rNorm * rNorm);
            density = math.max(density, blob * blob * d.w);
          }
        }

        // High-frequency fine spray speckle inside the droplets
        final hash =
            (((x * 73856093) ^ (y * 19349663)) & 0x7fffffff) / 0x7fffffff;
        final speckle = 0.78 + 0.22 * hash;
        final alpha = (density * outerEnvelope * speckle * 255.0)
            .round()
            .clamp(0, 255);

        pixels[out++] = 255;
        pixels[out++] = 248;
        pixels[out++] = 238;
        pixels[out++] = alpha;
      }
    }

    return Texture2D.fromPixels(pixels, size, size);
  }
}
