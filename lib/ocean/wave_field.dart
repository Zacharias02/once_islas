import 'dart:math' as math;
import 'package:vector_math/vector_math.dart' as vm;

/// One Gerstner swell component shared identically between CPU buoyancy
/// (`WaveField`) and the GPU vertex shader (`assets/materials/ocean.fmat`).
class GerstnerWave {
  const GerstnerWave({
    required this.dirX,
    required this.dirZ,
    required this.amplitude,
    required this.frequency,
    required this.speed,
    required this.steepness,
  });

  final double dirX;
  final double dirZ;
  final double amplitude;
  final double frequency;
  final double speed;
  final double steepness;
}

/// Sampled ocean surface elevation, normal, and Jacobian folding factor at (x, z, t).
class WaveSample {
  const WaveSample({
    required this.height,
    required this.normal,
    required this.jacobian,
  });

  final double height;
  final vm.Vector3 normal;
  final double jacobian;
}

/// CPU mirror of the 16-wave 3-cascade Poseidon Gerstner ocean surface in
/// `assets/materials/ocean.fmat`.
class WaveField {
  const WaveField._();

  /// Canonical 16-wave 3-cascade spectrum matching `assets/materials/ocean.fmat` 1:1.
  static const List<GerstnerWave> waves = <GerstnerWave>[
    // Cascade 0: Long Ocean Swells (4 waves)
    GerstnerWave(
      dirX: 0.80,
      dirZ: 0.60,
      amplitude: 0.240,
      frequency: 0.12,
      speed: 1.25,
      steepness: 0.54,
    ),
    GerstnerWave(
      dirX: 0.35,
      dirZ: 0.94,
      amplitude: 0.180,
      frequency: 0.17,
      speed: 1.50,
      steepness: 0.50,
    ),
    GerstnerWave(
      dirX: -0.38,
      dirZ: 0.92,
      amplitude: 0.135,
      frequency: 0.24,
      speed: 1.78,
      steepness: 0.46,
    ),
    GerstnerWave(
      dirX: 0.93,
      dirZ: 0.37,
      amplitude: 0.105,
      frequency: 0.31,
      speed: 2.02,
      steepness: 0.44,
    ),

    // Cascade 1: Intermediate Wind Waves (6 waves)
    GerstnerWave(
      dirX: 0.68,
      dirZ: 0.73,
      amplitude: 0.082,
      frequency: 0.42,
      speed: 2.35,
      steepness: 0.42,
    ),
    GerstnerWave(
      dirX: 0.91,
      dirZ: -0.41,
      amplitude: 0.068,
      frequency: 0.54,
      speed: 2.68,
      steepness: 0.40,
    ),
    GerstnerWave(
      dirX: -0.65,
      dirZ: 0.76,
      amplitude: 0.056,
      frequency: 0.68,
      speed: 3.00,
      steepness: 0.38,
    ),
    GerstnerWave(
      dirX: 0.52,
      dirZ: 0.85,
      amplitude: 0.046,
      frequency: 0.85,
      speed: 3.35,
      steepness: 0.36,
    ),
    GerstnerWave(
      dirX: -0.22,
      dirZ: 0.98,
      amplitude: 0.038,
      frequency: 1.05,
      speed: 3.72,
      steepness: 0.34,
    ),
    GerstnerWave(
      dirX: 0.84,
      dirZ: 0.54,
      amplitude: 0.032,
      frequency: 1.28,
      speed: 4.10,
      steepness: 0.32,
    ),

    // Cascade 2: Short Gravity Chop (6 waves)
    GerstnerWave(
      dirX: 0.75,
      dirZ: 0.66,
      amplitude: 0.025,
      frequency: 1.55,
      speed: 4.50,
      steepness: 0.30,
    ),
    GerstnerWave(
      dirX: 0.41,
      dirZ: 0.91,
      amplitude: 0.020,
      frequency: 1.85,
      speed: 4.92,
      steepness: 0.28,
    ),
    GerstnerWave(
      dirX: -0.53,
      dirZ: 0.85,
      amplitude: 0.016,
      frequency: 2.20,
      speed: 5.38,
      steepness: 0.26,
    ),
    GerstnerWave(
      dirX: 0.96,
      dirZ: 0.28,
      amplitude: 0.013,
      frequency: 2.60,
      speed: 5.85,
      steepness: 0.24,
    ),
    GerstnerWave(
      dirX: 0.62,
      dirZ: -0.78,
      amplitude: 0.010,
      frequency: 3.05,
      speed: 6.32,
      steepness: 0.22,
    ),
    GerstnerWave(
      dirX: 0.71,
      dirZ: 0.70,
      amplitude: 0.008,
      frequency: 3.50,
      speed: 6.80,
      steepness: 0.20,
    ),
  ];

  /// Evaluates the exact Gerstner wave height, normal, and Jacobian at world `(x, z)`
  /// and elapsed time `timeSeconds`.
  static WaveSample sampleAt(
    double x,
    double z,
    double timeSeconds, {
    double shallowDamping = 1.0,
  }) {
    final damp = shallowDamping.clamp(0.0, 1.0);
    if (damp <= 1e-5) {
      return WaveSample(
        height: 0.0,
        normal: vm.Vector3(0.0, 1.0, 0.0),
        jacobian: 1.0,
      );
    }

    var height = 0.0;
    var tx = 1.0, ty = 0.0, tz = 0.0;
    var bx = 0.0, by = 0.0, bz = 1.0;
    var jxx = 1.0, jzz = 1.0, jxz = 0.0;
    final numWaves = waves.length.toDouble();

    for (var i = 0; i < waves.length; i++) {
      final w = waves[i];
      final len = math.sqrt(w.dirX * w.dirX + w.dirZ * w.dirZ);
      final dx = w.dirX / len;
      final dz = w.dirZ / len;
      final a = w.amplitude * damp;
      final phase = (dx * x + dz * z) * w.frequency + timeSeconds * w.speed;
      final c = math.cos(phase);
      final s = math.sin(phase);
      final denom = math.max(a * w.frequency * numWaves, 1e-4);
      final q = w.steepness / denom;
      final wa = w.frequency * a;

      height += a * s;

      final qwaSin = q * wa * s;
      final waCos = wa * c;

      tx += -dx * dx * qwaSin;
      ty += dx * waCos;
      tz += -dx * dz * qwaSin;

      bx += -dx * dz * qwaSin;
      by += dz * waCos;
      bz += -dz * dz * qwaSin;

      jxx -= dx * dx * qwaSin;
      jzz -= dz * dz * qwaSin;
      jxz -= dx * dz * qwaSin;
    }

    final tangent = vm.Vector3(tx, ty, tz);
    final binormal = vm.Vector3(bx, by, bz);
    final normal = binormal.cross(tangent);
    if (normal.length2 > 1e-10) {
      normal.normalize();
    } else {
      normal.setValues(0.0, 1.0, 0.0);
    }

    return WaveSample(
      height: height,
      normal: normal,
      jacobian: jxx * jzz - jxz * jxz,
    );
  }
}
