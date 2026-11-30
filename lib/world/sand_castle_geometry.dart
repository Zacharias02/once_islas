import 'dart:math' as math;
import 'dart:typed_data';

import 'package:vector_math/vector_math.dart' as vm;

import 'raw_mesh.dart';

export 'raw_mesh.dart';

/// The finished sculpture, split by material.
class SandCastleMeshes {
  SandCastleMeshes({
    required this.base,
    required this.body,
    required this.letters,
    required this.dark,
  });

  /// Damp, darker sand: the plinth and the block carrying the small lettering.
  final RawMesh base;

  /// Cap slab, towers, walls and roofs.
  final RawMesh body;

  /// Lighter sand for the chunky block letters and the stone bridge.
  final RawMesh letters;

  /// Windows and doorways (dark openings).
  final RawMesh dark;
}

/// Procedural "Google DevFest ZamPen 2026" sand sculpture: chunky block
/// letters standing on a sand block, a cap slab and a little castle with
/// conical towers, battlements, an arched stone bridge, stairs and a gabled
/// house on top. Local axes: `+X` reads left to right, `+Y` up, `+Z` is the
/// front (the side the text faces). The ground sits at `y = 0`.
class SandCastleGeometry {
  SandCastleGeometry._();

  static const double halfWidth = 3.0;
  static const double plinthHalfWidth = 3.4;
  static const double plinthHalfDepth = 1.15;
  static const double blockHeight = 0.5;
  static const double letterHeight = 0.80;
  static const double capBottom = blockHeight + letterHeight;
  static const double capTop = capBottom + 0.20;
  static const double blockHalfDepth = 0.55;
  static const double castleStretch = 1.35;
  static const double totalHeight = capTop + 0.70 * castleStretch;

  static SandCastleMeshes build() {
    final base = RawMesh();
    final body = RawMesh();
    final letters = RawMesh();
    final dark = RawMesh();
    _foundation(base, body);
    _lettering(letters);

    final castleBody = RawMesh();
    final castleStone = RawMesh();
    final castleDark = RawMesh();
    _castle(castleBody, castleStone, castleDark);
    for (final pair in <(RawMesh, RawMesh)>[
      (castleBody, body),
      (castleStone, letters),
      (castleDark, dark),
    ]) {
      pair.$2.appendScaled(
        pair.$1,
        sx: 0.92,
        sy: castleStretch,
        sz: 1.1,
        pivotY: capTop,
      );
    }
    return SandCastleMeshes(
      base: base,
      body: body,
      letters: letters,
      dark: dark,
    );
  }

  // ---------------------------------------------------------------------
  // Foundation: plinth + base block + cap slab
  // ---------------------------------------------------------------------
  static void _foundation(RawMesh base, RawMesh body) {
    // Low sand apron that also hides the terrain slope underneath
    base.box(
      cx: 0.0,
      cy: -1.0,
      cz: 0.0,
      sx: plinthHalfWidth * 2.0,
      sy: 1.0,
      sz: plinthHalfDepth * 2.0,
      bevel: 0.10,
    );
    // Base block carrying the small lettering on its front
    base.box(
      cx: 0.0,
      cy: 0.0,
      cz: 0.0,
      sx: halfWidth * 2.0,
      sy: blockHeight,
      sz: blockHalfDepth * 2.0,
      bevel: 0.05,
    );
    // Cap slab on top of the big letters
    body.box(
      cx: 0.0,
      cy: capBottom,
      cz: 0.0,
      sx: halfWidth * 2.0,
      sy: capTop - capBottom,
      sz: blockHalfDepth * 2.0,
      bevel: 0.04,
    );
  }

  // ---------------------------------------------------------------------
  // Lettering
  // ---------------------------------------------------------------------
  static void _lettering(RawMesh m) {
    // Big row: GOOGLE DEVFEST
    _textRow(
      m,
      'GOOGLE DEVFEST',
      baselineY: blockHeight,
      letterHeight: letterHeight,
      letterWidth: 0.34,
      stroke: 0.118,
      advance: 0.42,
      spaceAdvance: 0.26,
      zBack: -0.40,
      zFront: 0.42,
      bevel: 0.016,
    );
    // Small row on the front of the base block: ZAMPEN 2026
    _textRow(
      m,
      'ZAMPEN 2026',
      baselineY: 0.07,
      letterHeight: 0.36,
      letterWidth: 0.25,
      stroke: 0.08,
      advance: 0.32,
      spaceAdvance: 0.24,
      zBack: blockHalfDepth - 0.02,
      zFront: blockHalfDepth + 0.17,
      bevel: 0.014,
    );
  }

  static void _textRow(
    RawMesh m,
    String text, {
    required double baselineY,
    required double letterHeight,
    required double letterWidth,
    required double stroke,
    required double advance,
    required double spaceAdvance,
    required double zBack,
    required double zFront,
    required double bevel,
  }) {
    var width = 0.0;
    for (var i = 0; i < text.length; i++) {
      width += text[i] == ' ' ? spaceAdvance : advance;
    }
    width -= (advance - letterWidth);
    var x = -width / 2.0;
    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      if (ch == ' ') {
        x += spaceAdvance;
        continue;
      }
      _glyph(
        m,
        ch,
        x0: x,
        y0: baselineY,
        w: letterWidth,
        h: letterHeight,
        t: stroke,
        zBack: zBack,
        zFront: zFront,
        bevel: bevel,
      );
      x += advance;
    }
  }

  static List<vm.Vector2> _arc(
    double cx,
    double cy,
    double rx,
    double ry,
    double a0,
    double a1,
    int n,
  ) {
    return <vm.Vector2>[
      for (var i = 0; i <= n; i++)
        vm.Vector2(
          cx + rx * math.cos((a0 + (a1 - a0) * i / n) * math.pi / 180.0),
          cy + ry * math.sin((a0 + (a1 - a0) * i / n) * math.pi / 180.0),
        ),
    ];
  }

  static List<List<vm.Vector2>> _strokes(String ch) {
    vm.Vector2 p(double x, double y) => vm.Vector2(x, y);
    switch (ch) {
      case 'A':
        return <List<vm.Vector2>>[
          <vm.Vector2>[p(0, 0), p(.5, 1), p(1, 0)],
          <vm.Vector2>[p(.2, .36), p(.8, .36)],
        ];
      case 'D':
        return <List<vm.Vector2>>[
          <vm.Vector2>[
            p(0, 0),
            p(0, 1),
            p(.4, 1),
            ..._arc(.4, .5, .6, .5, 90, -90, 12).skip(1),
            p(0, 0),
          ],
        ];
      case 'E':
        return <List<vm.Vector2>>[
          <vm.Vector2>[p(1, 1), p(0, 1), p(0, 0), p(1, 0)],
          <vm.Vector2>[p(0, .5), p(.8, .5)],
        ];
      case 'F':
        return <List<vm.Vector2>>[
          <vm.Vector2>[p(1, 1), p(0, 1), p(0, 0)],
          <vm.Vector2>[p(0, .52), p(.8, .52)],
        ];
      case 'G':
        return <List<vm.Vector2>>[
          <vm.Vector2>[..._arc(.5, .5, .5, .5, 40, 360, 18), p(.55, .5)],
        ];
      case 'L':
        return <List<vm.Vector2>>[
          <vm.Vector2>[p(0, 1), p(0, 0), p(1, 0)],
        ];
      case 'M':
        return <List<vm.Vector2>>[
          <vm.Vector2>[p(0, 0), p(0, 1), p(.5, .4), p(1, 1), p(1, 0)],
        ];
      case 'N':
        return <List<vm.Vector2>>[
          <vm.Vector2>[p(0, 0), p(0, 1), p(1, 0), p(1, 1)],
        ];
      case 'O':
      case '0':
        return <List<vm.Vector2>>[_arc(.5, .5, .5, .5, 0, 360, 22)];
      case 'P':
        return <List<vm.Vector2>>[
          <vm.Vector2>[
            p(0, 0),
            p(0, 1),
            p(.45, 1),
            ..._arc(.45, .76, .55, .24, 90, -90, 12).skip(1),
            p(0, .52),
          ],
        ];
      case 'S':
        return <List<vm.Vector2>>[
          <vm.Vector2>[
            ..._arc(.5, .75, .5, .25, 35, 270, 14),
            ..._arc(.5, .25, .5, .25, 90, -145, 14).skip(1),
          ],
        ];
      case 'T':
        return <List<vm.Vector2>>[
          <vm.Vector2>[p(0, 1), p(1, 1)],
          <vm.Vector2>[p(.5, 1), p(.5, 0)],
        ];
      case 'V':
        return <List<vm.Vector2>>[
          <vm.Vector2>[p(0, 1), p(.5, 0), p(1, 1)],
        ];
      case 'Z':
        return <List<vm.Vector2>>[
          <vm.Vector2>[p(0, 1), p(1, 1), p(0, 0), p(1, 0)],
        ];
      case '2':
        return <List<vm.Vector2>>[
          <vm.Vector2>[
            ..._arc(.5, .72, .5, .28, 165, -25, 12),
            p(0, 0),
            p(1, 0),
          ],
        ];
      case '6':
        return <List<vm.Vector2>>[
          <vm.Vector2>[
            p(.9, .98),
            p(.55, 1.0),
            p(.25, .88),
            p(.07, .68),
            p(0, .45),
            ..._arc(.5, .3, .5, .3, 180, 540, 20),
          ],
        ];
    }
    return const <List<vm.Vector2>>[];
  }

  static void _glyph(
    RawMesh m,
    String ch, {
    required double x0,
    required double y0,
    required double w,
    required double h,
    required double t,
    required double zBack,
    required double zFront,
    required double bevel,
  }) {
    vm.Vector2 map(vm.Vector2 u) =>
        vm.Vector2(x0 + t / 2.0 + u.x * (w - t), y0 + t / 2.0 + u.y * (h - t));
    for (final line in _strokes(ch)) {
      final pts = <vm.Vector2>[for (final u in line) map(u)];
      for (var i = 0; i + 1 < pts.length; i++) {
        _stroke(m, pts[i], pts[i + 1], t, zBack, zFront, bevel);
      }
      for (final q in pts) {
        _joint(m, q, t, zBack, zFront, bevel);
      }
    }
  }

  static void _stroke(
    RawMesh m,
    vm.Vector2 a,
    vm.Vector2 b,
    double t,
    double zBack,
    double zFront,
    double bevel,
  ) {
    final d = b - a;
    final len = d.length;
    if (len < 1e-6) return;
    d.scale(1.0 / len);
    final nrm = vm.Vector2(-d.y, d.x);
    final ht = t / 2.0;
    vm.Vector3 pt(vm.Vector2 q, double ox, double oy) =>
        vm.Vector3(q.x + ox, q.y + oy, zBack);
    final base = <vm.Vector3>[
      pt(a, nrm.x * ht, nrm.y * ht),
      pt(b, nrm.x * ht, nrm.y * ht),
      pt(b, -nrm.x * ht, -nrm.y * ht),
      pt(a, -nrm.x * ht, -nrm.y * ht),
    ];
    final bv = math.min(bevel, ht * 0.9);
    final hi = ht - bv;
    final inset = <vm.Vector3>[
      pt(a + d * bv, nrm.x * hi, nrm.y * hi),
      pt(b - d * bv, nrm.x * hi, nrm.y * hi),
      pt(b - d * bv, -nrm.x * hi, -nrm.y * hi),
      pt(a + d * bv, -nrm.x * hi, -nrm.y * hi),
    ];
    m.prism(
      base,
      vm.Vector3(0.0, 0.0, 1.0),
      zFront - zBack,
      bevel: bv,
      inset: inset,
    );
  }

  static void _joint(
    RawMesh m,
    vm.Vector2 c,
    double t,
    double zBack,
    double zFront,
    double bevel,
  ) {
    const n = 8;
    final ht = t / 2.0;
    final r = ht * 0.975;
    final bv = math.min(bevel, ht * 0.9);
    final ri = r * (1.0 - bv / ht);
    final base = <vm.Vector3>[];
    final inset = <vm.Vector3>[];
    for (var i = 0; i < n; i++) {
      final a = 2.0 * math.pi * (i + 0.5) / n;
      base.add(vm.Vector3(c.x + r * math.cos(a), c.y + r * math.sin(a), zBack));
      inset.add(vm.Vector3(c.x + ri * math.cos(a), c.y + ri * math.sin(a), zBack));
    }
    m.prism(
      base,
      vm.Vector3(0.0, 0.0, 1.0),
      zFront - zBack,
      bevel: bv,
      inset: inset,
      smooth: true,
    );
  }

  // ---------------------------------------------------------------------
  // Castle on the cap slab
  // ---------------------------------------------------------------------
  static void _tower(
    RawMesh body,
    RawMesh dark, {
    required double x,
    required double z,
    required double r,
    required double bodyH,
    required double roofH,
    double y0 = capTop,
    bool door = false,
    int windows = 2,
  }) {
    body.cylinder(
      cx: x,
      cy: y0,
      cz: z,
      radius: r,
      height: bodyH,
      segments: 14,
      bevel: 0.012,
    );
    body.cone(
      cx: x,
      cy: y0 + bodyH,
      cz: z,
      radius: r * 1.22,
      height: roofH,
      segments: 14,
    );
    if (door) {
      dark.archPlate(
        bottom: vm.Vector3(x, y0, z + r),
        facing: 0.0,
        width: math.min(0.15, r * 0.8),
        height: math.min(0.22, bodyH * 0.55),
      );
    }
    final wy = y0 + bodyH * (door ? 0.72 : 0.52);
    final ww = math.max(0.04, r * 0.30);
    final wh = math.max(0.07, r * 0.55);
    final angles = <double>[0.0, 0.9, -0.9];
    for (var i = 0; i < windows && i < angles.length; i++) {
      final a = angles[i];
      dark.archPlate(
        bottom: vm.Vector3(x + (r - 0.004) * math.sin(a), wy, z + (r - 0.004) * math.cos(a)),
        facing: a,
        width: ww,
        height: wh,
        depth: 0.014,
        sink: 0.006,
      );
    }
  }

  static void _battlements(
    RawMesh m, {
    required double x0,
    required double x1,
    required double z,
    required double y,
    required double thick,
    double merlonW = 0.07,
    double gap = 0.06,
    double merlonH = 0.07,
  }) {
    var x = x0 + merlonW / 2.0;
    while (x + merlonW / 2.0 <= x1 + 1e-6) {
      m.box(
        cx: x,
        cy: y,
        cz: z,
        sx: merlonW,
        sy: merlonH,
        sz: thick,
        bevel: 0.008,
      );
      x += merlonW + gap;
    }
  }

  static void _wall(
    RawMesh body,
    RawMesh dark, {
    required double x0,
    required double x1,
    required double z,
    required double h,
    double thick = 0.14,
    double y0 = capTop,
    bool slits = true,
  }) {
    body.box(
      cx: (x0 + x1) / 2.0,
      cy: y0,
      cz: z,
      sx: x1 - x0,
      sy: h,
      sz: thick,
      bevel: 0.01,
    );
    _battlements(
      body,
      x0: x0,
      x1: x1,
      z: z,
      y: y0 + h,
      thick: thick,
    );
    if (slits) {
      var x = x0 + 0.16;
      while (x < x1 - 0.1) {
        dark.archPlate(
          bottom: vm.Vector3(x, y0 + h * 0.35, z + thick / 2.0),
          facing: 0.0,
          width: 0.035,
          height: h * 0.45,
          depth: 0.01,
          sink: 0.004,
        );
        x += 0.28;
      }
    }
  }

  static void _stairs(
    RawMesh m, {
    required double x0,
    required double z,
    required int steps,
    required double stepW,
    required double stepH,
    required double depth,
    required bool risingToRight,
    double y0 = capTop,
  }) {
    for (var i = 0; i < steps; i++) {
      final idx = risingToRight ? i : steps - 1 - i;
      final cx = x0 + stepW * (i + 0.5);
      final hgt = stepH * (idx + 1);
      m.box(
        cx: cx,
        cy: y0,
        cz: z,
        sx: stepW,
        sy: hgt,
        sz: depth,
        bevel: 0.006,
      );
    }
  }

  /// Gabled roof: triangle in the XY plane extruded along local Z.
  static void _gable(
    RawMesh m, {
    required double cx,
    required double cy,
    required double cz,
    required double width,
    required double height,
    required double depth,
  }) {
    final base = <vm.Vector3>[
      vm.Vector3(cx - width / 2.0, cy, cz - depth / 2.0),
      vm.Vector3(cx + width / 2.0, cy, cz - depth / 2.0),
      vm.Vector3(cx, cy + height, cz - depth / 2.0),
    ];
    m.prism(base, vm.Vector3(0.0, 0.0, 1.0), depth);
  }

  static void _bridge(
    RawMesh body,
    RawMesh stone, {
    required double xc,
    double y0 = capTop,
  }) {
    const rIn = 0.17;
    const rOut = 0.27;
    const depth = 0.30;
    const n = 9;
    const zc = 0.0;
    vm.Vector3 pt(double a, double r) =>
        vm.Vector3(xc + r * math.cos(a), y0 + r * math.sin(a), zc - depth / 2.0);
    final z = vm.Vector3(0.0, 0.0, 1.0);
    for (var k = 0; k < n; k++) {
      final a0 = math.pi - math.pi * k / n;
      final a1 = math.pi - math.pi * (k + 1) / n;
      final target = k.isEven ? body : stone;
      target.prism(
        <vm.Vector3>[pt(a0, rIn), pt(a0, rOut), pt(a1, rOut), pt(a1, rIn)],
        z,
        depth,
        bevel: 0.012,
      );
    }
    // Spandrel fill between the arch ring and the deck
    const m = 6;
    for (final side in <double>[-1.0, 1.0]) {
      final corner = vm.Vector3(xc + side * rOut, y0 + rOut, zc - depth / 2.0);
      for (var k = 0; k < m; k++) {
        final a0 = (side < 0 ? math.pi : 0.0) + (side < 0 ? -1 : 1) * 0.0;
        final t0 = math.pi / 2.0 * k / m;
        final t1 = math.pi / 2.0 * (k + 1) / m;
        final ang0 = side < 0 ? math.pi - t0 : t0;
        final ang1 = side < 0 ? math.pi - t1 : t1;
        body.prism(
          <vm.Vector3>[pt(ang0, rOut), pt(ang1, rOut), corner],
          z,
          depth,
        );
        if (a0 < -100) return;
      }
    }
    // Outer piers either side of the arch
    for (final side in <double>[-1.0, 1.0]) {
      body.box(
        cx: xc + side * (rOut + 0.10),
        cy: y0,
        cz: zc,
        sx: 0.20,
        sy: rOut,
        sz: depth,
        bevel: 0.012,
      );
    }
    // Deck
    body.box(
      cx: xc,
      cy: y0 + rOut,
      cz: zc,
      sx: (rOut + 0.20) * 2.0,
      sy: 0.07,
      sz: depth,
      bevel: 0.015,
    );
    // Low parapets along the deck
    for (final zz in <double>[zc - depth / 2.0 + 0.025, zc + depth / 2.0 - 0.025]) {
      stone.box(
        cx: xc,
        cy: y0 + rOut + 0.07,
        cz: zz,
        sx: (rOut + 0.20) * 2.0,
        sy: 0.05,
        sz: 0.05,
        bevel: 0.008,
      );
    }
  }

  static void _castle(RawMesh body, RawMesh stone, RawMesh dark) {
    const y0 = capTop;

    // --- Left cluster -------------------------------------------------
    _tower(body, dark, x: -2.78, z: -0.08, r: 0.18, bodyH: 0.34, roofH: 0.30);
    _tower(body, dark, x: -2.42, z: 0.06, r: 0.13, bodyH: 0.46, roofH: 0.24);
    _tower(body, dark, x: -2.08, z: -0.12, r: 0.15, bodyH: 0.28, roofH: 0.26);
    _tower(body, dark, x: -1.86, z: 0.14, r: 0.10, bodyH: 0.18, roofH: 0.18, windows: 1);
    _wall(body, dark, x0: -3.0, x1: -1.72, z: 0.28, h: 0.16, thick: 0.14);

    // --- Tall slender tower ------------------------------------------
    _tower(body, dark, x: -1.42, z: -0.02, r: 0.12, bodyH: 0.52, roofH: 0.30);
    _wall(body, dark, x0: -1.62, x1: -0.88, z: 0.20, h: 0.20, thick: 0.14);

    // --- Stairs up to the gate tower ---------------------------------
    _stairs(
      body,
      x0: -1.06,
      z: 0.12,
      steps: 5,
      stepW: 0.11,
      stepH: 0.055,
      depth: 0.30,
      risingToRight: true,
    );

    // --- Gate tower with arched doorway ------------------------------
    _tower(body, dark, x: -0.42, z: 0.0, r: 0.22, bodyH: 0.42, roofH: 0.34, door: true);

    // --- Stone arch bridge -------------------------------------------
    _bridge(body, stone, xc: 0.22);

    // --- Tower right of the bridge -----------------------------------
    _tower(body, dark, x: 0.88, z: 0.02, r: 0.16, bodyH: 0.44, roofH: 0.28, door: true);

    // --- Gabled house -------------------------------------------------
    const hx = 1.42;
    body.box(cx: hx, cy: y0, cz: 0.0, sx: 0.50, sy: 0.30, sz: 0.38, bevel: 0.012);
    _gable(body, cx: hx, cy: y0 + 0.30, cz: 0.0, width: 0.58, height: 0.22, depth: 0.44);
    dark.archPlate(
      bottom: vm.Vector3(hx, y0, 0.19),
      facing: 0.0,
      width: 0.10,
      height: 0.17,
    );
    for (final dx in <double>[-0.16, 0.16]) {
      dark.archPlate(
        bottom: vm.Vector3(hx + dx, y0 + 0.17, 0.19),
        facing: 0.0,
        width: 0.05,
        height: 0.08,
        depth: 0.012,
        sink: 0.005,
      );
    }

    // --- Right cluster / keep ----------------------------------------
    body.box(cx: 2.08, cy: y0, cz: 0.0, sx: 0.46, sy: 0.26, sz: 0.38, bevel: 0.012);
    _battlements(body, x0: 1.85, x1: 2.31, z: 0.0, y: y0 + 0.26, thick: 0.38);
    _tower(body, dark, x: 1.78, z: 0.14, r: 0.11, bodyH: 0.34, roofH: 0.24, windows: 1);
    _tower(body, dark, x: 2.36, z: -0.10, r: 0.11, bodyH: 0.30, roofH: 0.22, windows: 1);
    _tower(body, dark, x: 2.68, z: 0.0, r: 0.18, bodyH: 0.40, roofH: 0.30);
    _tower(body, dark, x: 2.98, z: -0.14, r: 0.12, bodyH: 0.22, roofH: 0.20, windows: 1);
    _wall(body, dark, x0: 2.30, x1: 2.92, z: 0.30, h: 0.14, thick: 0.12, slits: false);
    _stairs(
      body,
      x0: 2.30,
      z: 0.18,
      steps: 5,
      stepW: 0.12,
      stepH: 0.045,
      depth: 0.24,
      risingToRight: true,
    );
  }
}

/// Procedural, tileable beach-sand albedo that follows the colours and grain of
/// the island terrain shader (warm golden sand, powdery patches, coral-rose
/// tint, soft ripples and fine speckles).
class SandTexture {
  SandTexture._();

  static double _hash(int x, int y, int seed) {
    var h = (x * 374761393 + y * 668265263 + seed * 1442695041) & 0xFFFFFFFF;
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF;
    h = h ^ (h >> 16);
    return (h & 0xFFFF) / 65535.0;
  }

  static double _vnoise(double u, double v, int period, int seed) {
    final fx = u * period;
    final fy = v * period;
    final x0 = fx.floor();
    final y0 = fy.floor();
    final tx = fx - x0;
    final ty = fy - y0;
    final sx = tx * tx * (3.0 - 2.0 * tx);
    final sy = ty * ty * (3.0 - 2.0 * ty);
    double h(int xx, int yy) => _hash(xx % period, yy % period, seed);
    final a = h(x0, y0);
    final b = h(x0 + 1, y0);
    final c = h(x0, y0 + 1);
    final d = h(x0 + 1, y0 + 1);
    return (a + (b - a) * sx) + ((c + (d - c) * sx) - (a + (b - a) * sx)) * sy;
  }

  static double _fbm(double u, double v, int period, int octaves, int seed) {
    var sum = 0.0;
    var amp = 0.5;
    var norm = 0.0;
    var p = period;
    for (var i = 0; i < octaves; i++) {
      sum += _vnoise(u, v, p, seed + i) * amp;
      norm += amp;
      amp *= 0.5;
      p *= 2;
    }
    return sum / norm;
  }

  /// RGBA8888 pixels of a `size x size` tileable sand texture.
  static Uint8List buildPixels(int size) {
    final px = Uint8List(size * size * 4);
    const warm = <double>[0.95, 0.74, 0.40];
    const powder = <double>[0.99, 0.82, 0.50];
    const coral = <double>[0.92, 0.68, 0.34];
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        final u = x / size;
        final v = y / size;
        final macro = _fbm(u, v, 3, 4, 1);
        final mid = _fbm(u, v, 8, 3, 7);
        final micro = _vnoise(u, v, 64, 3);
        final grain = _hash(x, y, 9);
        final ripple =
            math.sin((u * 4.0 + v * 3.0) * 2.0 * math.pi + mid * 4.0) * 0.5 +
            0.5;
        var shade =
            0.92 + 0.07 * ripple + 0.10 * (micro - 0.5) + 0.16 * (grain - 0.5);
        if (_hash(x, y, 17) > 0.985) shade *= 0.74;
        final cw = macro * 0.45;
        final cp = 0.25 + 0.45 * mid;
        final o = (y * size + x) * 4;
        for (var k = 0; k < 3; k++) {
          var c = warm[k] + (coral[k] - warm[k]) * cw;
          c = c + (powder[k] - c) * cp;
          px[o + k] = (c * shade * 255.0).clamp(0.0, 255.0).round();
        }
        px[o + 3] = 255;
      }
    }
    return px;
  }
}
