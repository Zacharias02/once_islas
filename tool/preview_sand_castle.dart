// Offline software preview of the procedural sand sculpture.
//
//   dart run tool/preview_sand_castle.dart <output-dir>
//
// Renders a few flat-shaded PNG views so the geometry can be checked without
// launching the game.
import 'dart:io';
import 'dart:math' as math;

import 'package:image/image.dart' as img;
import 'package:once_islas/world/sand_castle_geometry.dart';
import 'package:vector_math/vector_math.dart' as vm;

class _Layer {
  _Layer(this.mesh, this.color);
  final RawMesh mesh;
  final vm.Vector3 color;
}

void main(List<String> args) {
  final outDir = args.isNotEmpty ? args.first : '.';
  Directory(outDir).createSync(recursive: true);

  final meshes = SandCastleGeometry.build();
  final layers = <_Layer>[
    _Layer(meshes.base, vm.Vector3(0.66, 0.50, 0.30)),
    _Layer(meshes.body, vm.Vector3(0.84, 0.72, 0.52)),
    _Layer(meshes.letters, vm.Vector3(0.94, 0.83, 0.62)),
    _Layer(meshes.dark, vm.Vector3(0.12, 0.09, 0.06)),
  ];
  stdout.writeln(
    'body: ${meshes.body.vertexCount} verts / ${meshes.body.triangleCount} tris',
  );
  stdout.writeln(
    'letters: ${meshes.letters.vertexCount} verts / ${meshes.letters.triangleCount} tris',
  );
  stdout.writeln(
    'dark: ${meshes.dark.vertexCount} verts / ${meshes.dark.triangleCount} tris',
  );

  // Ground plane
  final ground = RawMesh();
  const g = 12.0;
  ground.quad(
    vm.Vector3(-g, 0.0, -g),
    vm.Vector3(g, 0.0, -g),
    vm.Vector3(g, 0.0, g),
    vm.Vector3(-g, 0.0, g),
    vm.Vector3(0, 1, 0),
  );
  layers.add(_Layer(ground, vm.Vector3(0.80, 0.76, 0.62)));

  void view(
    String name,
    vm.Vector3 eye,
    vm.Vector3 target, {
    double fov = 36.0,
    int w = 1400,
    int h = 600,
  }) {
    final image = _render(layers, eye, target, fov, w, h);
    File('$outDir/$name.png').writeAsBytesSync(img.encodePng(image));
    stdout.writeln('wrote $name.png');
  }

  view('front', vm.Vector3(0, 1.3, 10.5), vm.Vector3(0, 1.0, 0));
  view('three_quarter', vm.Vector3(6.5, 3.0, 7.0), vm.Vector3(0, 0.9, 0), h: 700);
  view('castle_close', vm.Vector3(-1.2, 2.6, 4.2), vm.Vector3(-0.8, 1.7, 0),
      fov: 40, h: 700);
  view('text_close', vm.Vector3(0, 1.1, 5.2), vm.Vector3(0, 0.8, 0), fov: 50, h: 700);
  view('back', vm.Vector3(-4.5, 2.5, -8.0), vm.Vector3(0, 1.0, 0), h: 650);
}

img.Image _render(
  List<_Layer> layers,
  vm.Vector3 eye,
  vm.Vector3 target,
  double fovDeg,
  int w,
  int h,
) {
  final image = img.Image(width: w, height: h);
  // Sky gradient
  for (var y = 0; y < h; y++) {
    final t = y / (h - 1);
    final r = (150 + 70 * t).round();
    final gg = (200 + 40 * t).round();
    final b = (240 - 10 * t).round();
    for (var x = 0; x < w; x++) {
      image.setPixelRgb(x, y, r, gg, b);
    }
  }
  final zbuf = List<double>.filled(w * h, double.infinity);

  final view = vm.makeViewMatrix(eye, target, vm.Vector3(0, 1, 0));
  final proj = vm.makePerspectiveMatrix(fovDeg * math.pi / 180.0, w / h, 0.1, 100.0);
  final vp = proj * view;
  final light = vm.Vector3(-0.45, 0.8, 0.55).normalized();

  vm.Vector4 toClip(double x, double y, double z) =>
      vp.transformed(vm.Vector4(x, y, z, 1.0));

  for (final layer in layers) {
    final m = layer.mesh;
    final pos = m.positions;
    final nor = m.normals;
    final idx = m.indices;
    for (var t = 0; t + 2 < idx.length; t += 3) {
      final i0 = idx[t];
      final i1 = idx[t + 1];
      final i2 = idx[t + 2];
      final p0 = vm.Vector3(pos[i0 * 3], pos[i0 * 3 + 1], pos[i0 * 3 + 2]);
      final p1 = vm.Vector3(pos[i1 * 3], pos[i1 * 3 + 1], pos[i1 * 3 + 2]);
      final p2 = vm.Vector3(pos[i2 * 3], pos[i2 * 3 + 1], pos[i2 * 3 + 2]);
      // Back-face cull using the geometric normal (winding faces outward).
      final gn = (p1 - p0).cross(p2 - p0);
      if (gn.dot(eye - p0) <= 0) continue;

      final c0 = toClip(p0.x, p0.y, p0.z);
      final c1 = toClip(p1.x, p1.y, p1.z);
      final c2 = toClip(p2.x, p2.y, p2.z);
      if (c0.w <= 0.05 || c1.w <= 0.05 || c2.w <= 0.05) continue;
      final sx = <double>[
        (c0.x / c0.w * 0.5 + 0.5) * w,
        (c1.x / c1.w * 0.5 + 0.5) * w,
        (c2.x / c2.w * 0.5 + 0.5) * w,
      ];
      final sy = <double>[
        (1.0 - (c0.y / c0.w * 0.5 + 0.5)) * h,
        (1.0 - (c1.y / c1.w * 0.5 + 0.5)) * h,
        (1.0 - (c2.y / c2.w * 0.5 + 0.5)) * h,
      ];
      final sz = <double>[c0.z / c0.w, c1.z / c1.w, c2.z / c2.w];
      final minX = math.max(0, sx.reduce(math.min).floor());
      final maxX = math.min(w - 1, sx.reduce(math.max).ceil());
      final minY = math.max(0, sy.reduce(math.min).floor());
      final maxY = math.min(h - 1, sy.reduce(math.max).ceil());
      final area = (sx[1] - sx[0]) * (sy[2] - sy[0]) - (sx[2] - sx[0]) * (sy[1] - sy[0]);
      if (area.abs() < 1e-9) continue;
      final n0 = vm.Vector3(nor[i0 * 3], nor[i0 * 3 + 1], nor[i0 * 3 + 2]);
      final n1 = vm.Vector3(nor[i1 * 3], nor[i1 * 3 + 1], nor[i1 * 3 + 2]);
      final n2 = vm.Vector3(nor[i2 * 3], nor[i2 * 3 + 1], nor[i2 * 3 + 2]);
      for (var y = minY; y <= maxY; y++) {
        for (var x = minX; x <= maxX; x++) {
          final px = x + 0.5;
          final py = y + 0.5;
          final w0 = ((sx[1] - px) * (sy[2] - py) - (sx[2] - px) * (sy[1] - py)) / area;
          final w1 = ((sx[2] - px) * (sy[0] - py) - (sx[0] - px) * (sy[2] - py)) / area;
          final w2 = 1.0 - w0 - w1;
          if (w0 < 0 || w1 < 0 || w2 < 0) continue;
          final z = w0 * sz[0] + w1 * sz[1] + w2 * sz[2];
          final zi = y * w + x;
          if (z >= zbuf[zi]) continue;
          zbuf[zi] = z;
          final n = (n0 * w0 + n1 * w1 + n2 * w2)..normalize();
          final lam = math.max(0.0, n.dot(light));
          final sky = 0.5 + 0.5 * n.y;
          final shade = 0.30 + 0.55 * lam + 0.20 * sky;
          image.setPixelRgb(
            x,
            y,
            (layer.color.x * shade * 255).clamp(0, 255).round(),
            (layer.color.y * shade * 255).clamp(0, 255).round(),
            (layer.color.z * shade * 255).clamp(0, 255).round(),
          );
        }
      }
    }
  }
  return image;
}
