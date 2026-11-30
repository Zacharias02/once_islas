import 'dart:math' as math;
import 'dart:typed_data';

import 'package:vector_math/vector_math.dart' as vm;

/// Plain vertex/index arrays for one material of a procedural mesh.
///
/// Kept free of any `flutter_scene` types so it can also run in a plain Dart
/// preview tool (`tool/preview_sand_castle.dart`).
class RawMesh {
  final List<double> positions = <double>[];
  final List<double> normals = <double>[];
  final List<double> uvs = <double>[];
  final List<int> indices = <int>[];

  /// How many texture repeats per metre of sculpture surface.
  static const double uvScale = 0.85;

  int get vertexCount => positions.length ~/ 3;
  int get triangleCount => indices.length ~/ 3;

  Float32List get positionArray => Float32List.fromList(positions);
  Float32List get normalArray => Float32List.fromList(normals);
  Float32List get uvArray => Float32List.fromList(uvs);

  /// Box-projected texture coordinates (dominant axis of the normal).
  void _addUv(double x, double y, double z, double nx, double ny, double nz) {
    final ax = nx.abs();
    final ay = ny.abs();
    final az = nz.abs();
    double u;
    double v;
    if (az >= ax && az >= ay) {
      u = x;
      v = y;
    } else if (ax >= ay) {
      u = z;
      v = y;
    } else {
      u = x;
      v = z;
    }
    uvs
      ..add(u * uvScale)
      ..add(v * uvScale);
  }

  /// Appends [other], stretched by `(sx, sy, sz)` about `(0, pivotY, 0)`.
  void appendScaled(
    RawMesh other, {
    double sx = 1.0,
    double sy = 1.0,
    double sz = 1.0,
    double pivotY = 0.0,
  }) {
    final base = vertexCount;
    for (var i = 0; i < other.vertexCount; i++) {
      positions
        ..add(other.positions[i * 3] * sx)
        ..add(pivotY + (other.positions[i * 3 + 1] - pivotY) * sy)
        ..add(other.positions[i * 3 + 2] * sz);
      final nx = other.normals[i * 3] / sx;
      final ny = other.normals[i * 3 + 1] / sy;
      final nz = other.normals[i * 3 + 2] / sz;
      final len = math.sqrt(nx * nx + ny * ny + nz * nz);
      final inv = len > 1e-9 ? 1.0 / len : 1.0;
      normals
        ..add(nx * inv)
        ..add(ny * inv)
        ..add(nz * inv);
      _addUv(
        positions[positions.length - 3],
        positions[positions.length - 2],
        positions[positions.length - 1],
        nx * inv,
        ny * inv,
        nz * inv,
      );
    }
    for (final i in other.indices) {
      indices.add(base + i);
    }
  }

  int _vertex(vm.Vector3 p, vm.Vector3 n) {
    positions
      ..add(p.x)
      ..add(p.y)
      ..add(p.z);
    normals
      ..add(n.x)
      ..add(n.y)
      ..add(n.z);
    _addUv(p.x, p.y, p.z, n.x, n.y, n.z);
    return vertexCount - 1;
  }

  /// Adds a triangle; the winding is fixed so it faces the same way as the
  /// supplied vertex normals.
  void triN(
    vm.Vector3 a,
    vm.Vector3 b,
    vm.Vector3 c,
    vm.Vector3 na,
    vm.Vector3 nb,
    vm.Vector3 nc,
  ) {
    final g = (b - a).cross(c - a);
    if (g.length2 < 1e-14) return;
    final flip = g.dot(na + nb + nc) < 0;
    final ia = _vertex(a, na);
    final ib = _vertex(flip ? c : b, flip ? nc : nb);
    final ic = _vertex(flip ? b : c, flip ? nb : nc);
    indices
      ..add(ia)
      ..add(ib)
      ..add(ic);
  }

  void tri(vm.Vector3 a, vm.Vector3 b, vm.Vector3 c, vm.Vector3 n) =>
      triN(a, b, c, n, n, n);

  /// Quad `a-b-c-d` with per-corner normals (4 shared vertices, 2 triangles).
  void quadN(
    vm.Vector3 a,
    vm.Vector3 b,
    vm.Vector3 c,
    vm.Vector3 d,
    vm.Vector3 na,
    vm.Vector3 nb,
    vm.Vector3 nc,
    vm.Vector3 nd,
  ) {
    final g = (b - a).cross(c - a) + (c - a).cross(d - a);
    if (g.length2 < 1e-14) return;
    final flip = g.dot(na + nb + nc + nd) < 0;
    final ia = _vertex(a, na);
    final ib = _vertex(b, nb);
    final ic = _vertex(c, nc);
    final id = _vertex(d, nd);
    if (flip) {
      indices
        ..addAll(<int>[ia, ic, ib])
        ..addAll(<int>[ia, id, ic]);
    } else {
      indices
        ..addAll(<int>[ia, ib, ic])
        ..addAll(<int>[ia, ic, id]);
    }
  }

  void quad(vm.Vector3 a, vm.Vector3 b, vm.Vector3 c, vm.Vector3 d, vm.Vector3 n) =>
      quadN(a, b, c, d, n, n, n, n);

  /// Convex polygon cap as a fan around its centroid.
  void cap(List<vm.Vector3> ring, vm.Vector3 n) {
    final c = vm.Vector3.zero();
    for (final p in ring) {
      c.add(p);
    }
    c.scale(1.0 / ring.length);
    final centre = _vertex(c, n);
    final first = vertexCount;
    for (final p in ring) {
      _vertex(p, n);
    }
    for (var i = 0; i < ring.length; i++) {
      final j = (i + 1) % ring.length;
      final a = c;
      final b = ring[i];
      final d = ring[j];
      final g = (b - a).cross(d - a);
      if (g.length2 < 1e-14) continue;
      if (g.dot(n) >= 0) {
        indices
          ..add(centre)
          ..add(first + i)
          ..add(first + j);
      } else {
        indices
          ..add(centre)
          ..add(first + j)
          ..add(first + i);
      }
    }
  }

  /// Extrudes a convex [base] polygon along [up] by [height] with an optional
  /// chamfer ([bevel]) around the top edge.
  void prism(
    List<vm.Vector3> base,
    vm.Vector3 up,
    double height, {
    double bevel = 0.0,
    List<vm.Vector3>? inset,
    bool smooth = false,
    bool capBase = true,
  }) {
    final n = base.length;
    final c = vm.Vector3.zero();
    for (final p in base) {
      c.add(p);
    }
    c.scale(1.0 / n);

    var b = bevel;
    List<vm.Vector3> ins = base;
    if (b > 0.0) {
      if (inset != null) {
        ins = inset;
      } else {
        var r = double.infinity;
        for (var i = 0; i < n; i++) {
          final e = base[(i + 1) % n] - base[i];
          final el = e.length;
          if (el < 1e-9) continue;
          final d = (c - base[i]).cross(e).length / el;
          if (d < r) r = d;
        }
        if (!r.isFinite || r <= b * 1.3) {
          b = math.min(b, r.isFinite ? r * 0.3 : 0.0);
        }
        final s = (r.isFinite && b > 0.0) ? 1.0 - b / r : 1.0;
        ins = <vm.Vector3>[for (final p in base) c + (p - c) * s];
      }
    }
    if (b > height * 0.8) b = height * 0.8;
    final hSide = b > 0.0 ? height - b : height;

    vm.Vector3 radial(vm.Vector3 p) {
      final r = p - c;
      r.addScaled(up, -r.dot(up));
      if (r.length2 < 1e-12) return up.clone();
      return r.normalized();
    }

    // Vertical walls
    for (var i = 0; i < n; i++) {
      final j = (i + 1) % n;
      final a0 = base[i];
      final a1 = base[j];
      final a2 = base[j] + up * hSide;
      final a3 = base[i] + up * hSide;
      if (smooth) {
        final ni = radial(base[i]);
        final nj = radial(base[j]);
        quadN(a0, a1, a2, a3, ni, nj, nj, ni);
      } else {
        final nf = (a1 - a0).cross(up);
        if (nf.length2 < 1e-14) continue;
        nf.normalize();
        final mid = (a0 + a1) * 0.5;
        if (nf.dot(mid - c) < 0) nf.negate();
        quad(a0, a1, a2, a3, nf);
      }
    }

    // Chamfer
    if (b > 0.0) {
      for (var i = 0; i < n; i++) {
        final j = (i + 1) % n;
        final a0 = base[i] + up * hSide;
        final a1 = base[j] + up * hSide;
        final b1 = ins[j] + up * height;
        final b0 = ins[i] + up * height;
        if (smooth) {
          final ni = (radial(base[i]) + up).normalized();
          final nj = (radial(base[j]) + up).normalized();
          quadN(a0, a1, b1, b0, ni, nj, nj, ni);
        } else {
          final nf = (a1 - a0).cross(b0 - a0);
          if (nf.length2 < 1e-14) continue;
          nf.normalize();
          if (nf.dot(up) < 0) nf.negate();
          quad(a0, a1, b1, b0, nf);
        }
      }
    }

    cap(<vm.Vector3>[for (final p in ins) p + up * height], up.clone());
    if (capBase) {
      cap(List<vm.Vector3>.of(base), -up);
    }
  }

  /// Axis-aligned (about Y, rotated by [yaw]) box standing on `y = cy`.
  void box({
    required double cx,
    required double cy,
    required double cz,
    required double sx,
    required double sy,
    required double sz,
    double yaw = 0.0,
    double bevel = 0.0,
    bool capBase = true,
  }) {
    final cs = math.cos(yaw);
    final sn = math.sin(yaw);
    vm.Vector3 pt(double lx, double lz) =>
        vm.Vector3(cx + lx * cs + lz * sn, cy, cz - lx * sn + lz * cs);
    final hx = sx / 2.0;
    final hz = sz / 2.0;
    final base = <vm.Vector3>[pt(-hx, -hz), pt(hx, -hz), pt(hx, hz), pt(-hx, hz)];
    final b = math.min(bevel, math.min(hx, hz) * 0.9);
    final ix = hx - b;
    final iz = hz - b;
    final inset = <vm.Vector3>[pt(-ix, -iz), pt(ix, -iz), pt(ix, iz), pt(-ix, iz)];
    prism(
      base,
      vm.Vector3(0.0, 1.0, 0.0),
      sy,
      bevel: b,
      inset: b > 0 ? inset : null,
      capBase: capBase,
    );
  }

  /// Round tower / pillar.
  void cylinder({
    required double cx,
    required double cy,
    required double cz,
    required double radius,
    required double height,
    int segments = 14,
    double bevel = 0.0,
    bool smooth = true,
  }) {
    final base = <vm.Vector3>[
      for (var i = 0; i < segments; i++)
        vm.Vector3(
          cx + radius * math.cos(2.0 * math.pi * i / segments),
          cy,
          cz + radius * math.sin(2.0 * math.pi * i / segments),
        ),
    ];
    prism(base, vm.Vector3(0.0, 1.0, 0.0), height, bevel: bevel, smooth: smooth);
  }

  /// Conical roof; the base disc faces down.
  void cone({
    required double cx,
    required double cy,
    required double cz,
    required double radius,
    required double height,
    int segments = 14,
  }) {
    final apex = vm.Vector3(cx, cy + height, cz);
    final ring = <vm.Vector3>[];
    final rn = <vm.Vector3>[];
    for (var i = 0; i < segments; i++) {
      final a = 2.0 * math.pi * i / segments;
      ring.add(vm.Vector3(cx + radius * math.cos(a), cy, cz + radius * math.sin(a)));
      rn.add(vm.Vector3(math.cos(a) * height, radius, math.sin(a) * height).normalized());
    }
    for (var i = 0; i < segments; i++) {
      final j = (i + 1) % segments;
      final am = 2.0 * math.pi * (i + 0.5) / segments;
      final na = vm.Vector3(math.cos(am) * height, radius, math.sin(am) * height)
          .normalized();
      triN(ring[i], ring[j], apex, rn[i], rn[j], na);
    }
    cap(ring, vm.Vector3(0.0, -1.0, 0.0));
  }

  /// Arched opening (rectangle + half circle) pressed onto a vertical surface.
  /// [bottom] is the middle of the lower edge, [facing] the outward yaw.
  void archPlate({
    required vm.Vector3 bottom,
    required double facing,
    required double width,
    required double height,
    double depth = 0.02,
    double sink = 0.008,
  }) {
    final d = vm.Vector3(math.sin(facing), 0.0, math.cos(facing));
    final right = vm.Vector3(math.cos(facing), 0.0, -math.sin(facing));
    final hw = width / 2.0;
    final springY = math.max(0.0, height - hw);
    final pts = <vm.Vector2>[
      vm.Vector2(-hw, 0.0),
      vm.Vector2(hw, 0.0),
      vm.Vector2(hw, springY),
    ];
    const steps = 6;
    for (var i = 1; i < steps; i++) {
      final a = math.pi * i / steps;
      pts.add(vm.Vector2(hw * math.cos(a), springY + hw * math.sin(a)));
    }
    pts.add(vm.Vector2(-hw, springY));
    final origin = bottom - d * sink;
    final base = <vm.Vector3>[
      for (final p in pts)
        origin + right * p.x + vm.Vector3(0.0, p.y, 0.0),
    ];
    prism(base, d, depth + sink, capBase: false);
  }

  /// Straight square bar of thickness [t] from [a] to [b] (struts, tow lines).
  void bar(vm.Vector3 a, vm.Vector3 b, double t, {bool smooth = false}) {
    final d = b - a;
    final len = d.length;
    if (len < 1e-6) return;
    final dir = d / len;
    final helper = dir.y.abs() < 0.9 ? vm.Vector3(0, 1, 0) : vm.Vector3(1, 0, 0);
    final p = dir.cross(helper).normalized();
    final q = dir.cross(p).normalized();
    final h = t / 2.0;
    prism(
      <vm.Vector3>[
        a + p * h + q * h,
        a - p * h + q * h,
        a - p * h - q * h,
        a + p * h - q * h,
      ],
      dir,
      len,
      smooth: smooth,
    );
  }

  /// Loft of elliptical rings along Z (fuselage-like bodies). Each ring is
  /// `(z, rx, ry, cy)`; the first and last ring are closed with end caps.
  void loft(
    List<({double z, double rx, double ry, double cy})> rings, {
    int segments = 14,
    double cx = 0.0,
  }) {
    List<vm.Vector3> ringPoints(({double z, double rx, double ry, double cy}) r) =>
        <vm.Vector3>[
          for (var i = 0; i < segments; i++)
            vm.Vector3(
              cx + r.rx * math.cos(2.0 * math.pi * i / segments),
              r.cy + r.ry * math.sin(2.0 * math.pi * i / segments),
              r.z,
            ),
        ];
    vm.Vector3 ringNormal(({double z, double rx, double ry, double cy}) r, int i) {
      final a = 2.0 * math.pi * i / segments;
      return vm.Vector3(math.cos(a) * r.ry, math.sin(a) * r.rx, 0.0).normalized();
    }

    for (var k = 0; k + 1 < rings.length; k++) {
      final r0 = rings[k];
      final r1 = rings[k + 1];
      final p0 = ringPoints(r0);
      final p1 = ringPoints(r1);
      for (var i = 0; i < segments; i++) {
        final j = (i + 1) % segments;
        quadN(
          p0[i],
          p0[j],
          p1[j],
          p1[i],
          ringNormal(r0, i),
          ringNormal(r0, j),
          ringNormal(r1, j),
          ringNormal(r1, i),
        );
      }
    }
    cap(ringPoints(rings.first), vm.Vector3(0.0, 0.0, -1.0));
    cap(ringPoints(rings.last), vm.Vector3(0.0, 0.0, 1.0));
  }
}

