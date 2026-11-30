import 'dart:math' as math;
import 'dart:typed_data';

import 'package:vector_math/vector_math.dart' as vm;

import 'raw_mesh.dart';

/// The vintage biplane, split by colour. Local axes: `+Z` is the nose,
/// `+Y` up and `+X` the plane's left.
class PlaneMeshes {
  PlaneMeshes({
    required this.red,
    required this.yellow,
    required this.blue,
    required this.green,
    required this.dark,
    required this.propeller,
  });

  final RawMesh red;
  final RawMesh yellow;
  final RawMesh blue;
  final RawMesh green;
  final RawMesh dark;

  /// Two-blade propeller, modelled around the origin; spin it about `Z`.
  final RawMesh propeller;
}

/// Raw cloth arrays for the waving banner.
class ClothArrays {
  ClothArrays({
    required this.positions,
    required this.normals,
    required this.uvs,
    required this.indices,
  });

  final Float32List positions;
  final Float32List normals;
  final Float32List uvs;
  final List<int> indices;
}

/// Procedural banner-towing plane and the cloth of its banner.
class BannerPlaneGeometry {
  BannerPlaneGeometry._();

  /// Where the tow lines attach at the tail (plane space).
  static const double towHookY = 0.25;
  static const double towHookZ = -6.0;

  /// Banner leading edge (the pole the lines connect to) and size.
  static const double leadZ = -14.5;
  static const double bannerLength = 26.0;
  static const double bannerHeight = 6.0;

  /// Propeller hub position (plane space).
  static const double propZ = 3.78;

  static const int _nx = 40;
  static const int _ny = 8;

  // ---------------------------------------------------------------------
  // Plane
  // ---------------------------------------------------------------------
  static PlaneMeshes buildPlane() {
    final red = RawMesh();
    final yellow = RawMesh();
    final blue = RawMesh();
    final green = RawMesh();
    final dark = RawMesh();
    final prop = RawMesh();

    // Fuselage (tail -> nose)
    red.loft(<({double z, double rx, double ry, double cy})>[
      (z: -6.2, rx: 0.10, ry: 0.16, cy: 0.28),
      (z: -4.6, rx: 0.30, ry: 0.36, cy: 0.20),
      (z: -2.4, rx: 0.52, ry: 0.62, cy: 0.06),
      (z: 0.0, rx: 0.70, ry: 0.80, cy: 0.0),
      (z: 2.2, rx: 0.72, ry: 0.80, cy: 0.0),
      (z: 3.4, rx: 0.64, ry: 0.70, cy: 0.0),
      (z: 3.62, rx: 0.34, ry: 0.38, cy: 0.0),
    ]);

    // Spinner
    _coneZ(blue, cz: 3.62, radius: 0.34, length: 0.52);

    // Engine cowling ring
    blue.loft(<({double z, double rx, double ry, double cy})>[
      (z: 3.18, rx: 0.665, ry: 0.725, cy: 0.0),
      (z: 3.42, rx: 0.665, ry: 0.725, cy: 0.0),
    ]);

    // Wings (biplane): top yellow, bottom blue
    yellow.box(
      cx: 0.0,
      cy: 1.30,
      cz: 0.8,
      sx: 12.6,
      sy: 0.18,
      sz: 2.1,
      bevel: 0.06,
    );
    blue.box(
      cx: 0.0,
      cy: -0.66,
      cz: 0.7,
      sx: 11.2,
      sy: 0.16,
      sz: 1.8,
      bevel: 0.055,
    );

    // Cabane and interplane struts
    for (final sx in <double>[-1.0, 1.0]) {
      dark.bar(
        vm.Vector3(sx * 0.45, 0.55, 0.3),
        vm.Vector3(sx * 0.95, 1.32, 0.35),
        0.10,
      );
      dark.bar(
        vm.Vector3(sx * 0.45, 0.55, 1.4),
        vm.Vector3(sx * 0.95, 1.32, 1.25),
        0.10,
      );
      for (final x in <double>[2.4, 4.9]) {
        dark.bar(
          vm.Vector3(sx * x, -0.58, 1.18),
          vm.Vector3(sx * x, 1.24, 1.18),
          0.11,
        );
        dark.bar(
          vm.Vector3(sx * x, -0.58, 0.32),
          vm.Vector3(sx * x, 1.24, 0.32),
          0.11,
        );
      }
    }

    // Tail: fin + rudder (green), stabilisers (yellow)
    _prismYZ(
      green,
      x: 0.0,
      thickness: 0.14,
      pts: <vm.Vector2>[
        vm.Vector2(0.37, -6.15),
        vm.Vector2(0.37, -4.25),
        vm.Vector2(1.85, -5.05),
        vm.Vector2(1.85, -5.75),
      ],
    );
    yellow.box(
      cx: 0.0,
      cy: 0.30,
      cz: -5.05,
      sx: 4.8,
      sy: 0.12,
      sz: 1.35,
      bevel: 0.04,
    );

    // Cockpit windshield and pilot
    dark.box(cx: 0.0, cy: 0.70, cz: 1.40, sx: 0.95, sy: 0.38, sz: 0.40, bevel: 0.05);
    yellow.cylinder(
      cx: 0.0,
      cy: 0.74,
      cz: 0.45,
      radius: 0.22,
      height: 0.34,
      segments: 10,
      bevel: 0.03,
    );

    // Landing gear
    for (final sx in <double>[-1.0, 1.0]) {
      dark.bar(
        vm.Vector3(sx * 0.50, -0.30, 1.35),
        vm.Vector3(sx * 1.00, -1.50, 2.05),
        0.12,
      );
      dark.bar(
        vm.Vector3(sx * 0.50, -0.30, 2.30),
        vm.Vector3(sx * 1.00, -1.50, 2.05),
        0.12,
      );
      _wheel(dark, x: sx * 1.05, y: -1.50, z: 2.05, radius: 0.46, width: 0.24);
    }
    dark.bar(vm.Vector3(-1.0, -1.50, 2.05), vm.Vector3(1.0, -1.50, 2.05), 0.10);
    dark.bar(vm.Vector3(0.0, 0.1, -5.6), vm.Vector3(0.0, -0.55, -5.9), 0.10);

    // Tow lines from the tail hook to both ends of the banner pole
    const poleTop = bannerHeight / 2.0;
    final hook = vm.Vector3(0.0, towHookY, towHookZ);
    dark.bar(hook, vm.Vector3(0.0, poleTop, leadZ), 0.07);
    dark.bar(hook, vm.Vector3(0.0, -poleTop, leadZ), 0.07);
    dark.bar(
      vm.Vector3(0.0, -poleTop, leadZ),
      vm.Vector3(0.0, poleTop, leadZ),
      0.16,
    );

    // Propeller (two blades through the hub)
    prop.box(cx: 0.0, cy: -1.55, cz: 0.0, sx: 0.20, sy: 3.1, sz: 0.07, bevel: 0.02);

    return PlaneMeshes(
      red: red,
      yellow: yellow,
      blue: blue,
      green: green,
      dark: dark,
      propeller: prop,
    );
  }

  /// Cone pointing along `+Z`.
  static void _coneZ(
    RawMesh m, {
    required double cz,
    required double radius,
    required double length,
    int segments = 14,
  }) {
    final apex = vm.Vector3(0.0, 0.0, cz + length);
    final ring = <vm.Vector3>[];
    final rn = <vm.Vector3>[];
    for (var i = 0; i < segments; i++) {
      final a = 2.0 * math.pi * i / segments;
      ring.add(vm.Vector3(radius * math.cos(a), radius * math.sin(a), cz));
      rn.add(
        vm.Vector3(math.cos(a) * length, math.sin(a) * length, radius).normalized(),
      );
    }
    for (var i = 0; i < segments; i++) {
      final j = (i + 1) % segments;
      final am = 2.0 * math.pi * (i + 0.5) / segments;
      final na = vm.Vector3(math.cos(am) * length, math.sin(am) * length, radius)
          .normalized();
      m.triN(ring[i], ring[j], apex, rn[i], rn[j], na);
    }
  }

  /// Convex polygon in the YZ plane extruded along `X` (fins, rudders).
  static void _prismYZ(
    RawMesh m, {
    required double x,
    required double thickness,
    required List<vm.Vector2> pts,
  }) {
    m.prism(
      <vm.Vector3>[
        for (final p in pts) vm.Vector3(x - thickness / 2.0, p.x, p.y),
      ],
      vm.Vector3(1.0, 0.0, 0.0),
      thickness,
      bevel: 0.03,
    );
  }

  /// Wheel whose axle runs along `X`.
  static void _wheel(
    RawMesh m, {
    required double x,
    required double y,
    required double z,
    required double radius,
    required double width,
    int segments = 14,
  }) {
    m.prism(
      <vm.Vector3>[
        for (var i = 0; i < segments; i++)
          vm.Vector3(
            x - width / 2.0,
            y + radius * math.sin(2.0 * math.pi * i / segments),
            z + radius * math.cos(2.0 * math.pi * i / segments),
          ),
      ],
      vm.Vector3(1.0, 0.0, 0.0),
      width,
      bevel: 0.05,
      smooth: true,
    );
  }

  // ---------------------------------------------------------------------
  // Banner cloth
  // ---------------------------------------------------------------------

  /// Number of vertices in the cloth mesh (two layers).
  static const int clothVertexCount = (_nx + 1) * (_ny + 1) * 2;

  /// Fixed triangle indices (the cloth topology never changes).
  static List<int> clothIndices() {
    final idx = <int>[];
    int v(int layer, int i, int j) =>
        layer * (_nx + 1) * (_ny + 1) + j * (_nx + 1) + i;
    for (var layer = 0; layer < 2; layer++) {
      for (var j = 0; j < _ny; j++) {
        for (var i = 0; i < _nx; i++) {
          final a = v(layer, i, j);
          final b = v(layer, i + 1, j);
          final c = v(layer, i + 1, j + 1);
          final d = v(layer, i, j + 1);
          if (layer == 0) {
            // +X facing layer
            idx.addAll(<int>[a, d, b, b, d, c]);
          } else {
            // -X facing layer
            idx.addAll(<int>[a, b, d, b, c, d]);
          }
        }
      }
    }
    return idx;
  }

  static vm.Vector3 _clothPoint(int i, int j, double t) {
    final u = i / _nx;
    final s = bannerLength * u;
    final v = j / _ny;
    final amp = 0.10 + 1.05 * math.pow(u, 1.25);
    final phase = s * 0.55 - t * 5.2;
    final x = amp * math.sin(phase) +
        0.30 * amp * math.sin(phase * 2.2 + 1.3 - t * 2.4) * u;
    final sag = -0.55 * math.pow(u, 1.6);
    final flutter = 0.12 * math.sin(phase * 0.9 + v * 2.2 - t * 3.7) * u;
    final y = bannerHeight / 2.0 - bannerHeight * v + sag + flutter;
    return vm.Vector3(x, y, leadZ - s);
  }

  /// Cloth positions/normals/UVs at time [t]. The two layers face opposite
  /// sides and run their text in opposite directions so it reads left-to-right
  /// from either side of the flight path.
  static ClothArrays buildCloth(double t) {
    const n = (_nx + 1) * (_ny + 1);
    final pos = Float32List(n * 2 * 3);
    final nor = Float32List(n * 2 * 3);
    final uv = Float32List(n * 2 * 2);
    for (var j = 0; j <= _ny; j++) {
      for (var i = 0; i <= _nx; i++) {
        final p = _clothPoint(i, j, t);
        final pi1 = _clothPoint(math.min(i + 1, _nx), j, t);
        final pi0 = _clothPoint(math.max(i - 1, 0), j, t);
        final pj1 = _clothPoint(i, math.min(j + 1, _ny), t);
        final pj0 = _clothPoint(i, math.max(j - 1, 0), t);
        final tangent = pi1 - pi0;
        final bitangent = pj1 - pj0;
        var nm = tangent.cross(bitangent);
        if (nm.length2 < 1e-12) nm = vm.Vector3(1.0, 0.0, 0.0);
        nm.normalize();
        // tangent x bitangent points to -X for this layout; make layer 0 face +X
        if (nm.x > 0) nm.negate();
        final front = -nm; // +X side
        final back = nm; // -X side
        final u = i / _nx;
        final vtex = j / _ny;
        final k = j * (_nx + 1) + i;
        void put(int layer, vm.Vector3 normal, double texU) {
          final o = (layer * n + k) * 3;
          final off = normal * 0.012;
          pos[o] = p.x + off.x;
          pos[o + 1] = p.y + off.y;
          pos[o + 2] = p.z + off.z;
          nor[o] = normal.x;
          nor[o + 1] = normal.y;
          nor[o + 2] = normal.z;
          final uo = (layer * n + k) * 2;
          uv[uo] = texU;
          uv[uo + 1] = vtex;
        }

        put(0, front, 1.0 - u);
        put(1, back, u);
      }
    }
    return ClothArrays(
      positions: pos,
      normals: nor,
      uvs: uv,
      indices: clothIndices(),
    );
  }
}
