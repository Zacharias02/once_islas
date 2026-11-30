import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:vector_math/vector_math.dart' as vm;

/// Generates CC0 PBR sand textures (calibrated to Poly Haven's `aerial_beach_01`
/// wind-rippled coral sand profile) and binary glTF 2.0 (`.glb`) models for:
/// - `assets/models/vinta.glb` (Moro outrigger sailboat with multicolored sail)
/// - `assets/models/nipa_hut.glb` (Stilt bamboo & thatched nipa hut)
/// - `assets/models/wooden_jetty.glb` (Weathered timber jetty on pilings)
/// - `assets/models/palm_tree.glb` (Curved coconut palm with arching fronds)
Future<void> main() async {
  Directory('assets/textures').createSync(recursive: true);
  Directory('assets/models').createSync(recursive: true);

  stdout.writeln('1/5 Generating aerial_beach_01 PBR sand textures...');
  _generateSandPbrTextures();

  stdout.writeln('2/5 Generating assets/models/vinta.glb...');
  File('assets/models/vinta.glb').writeAsBytesSync(_buildVintaGlb());

  stdout.writeln('3/5 Generating assets/models/nipa_hut.glb...');
  File('assets/models/nipa_hut.glb').writeAsBytesSync(_buildNipaHutGlb());

  stdout.writeln('4/5 Generating assets/models/wooden_jetty.glb...');
  File('assets/models/wooden_jetty.glb').writeAsBytesSync(_buildWoodenJettyGlb());

  stdout.writeln('5/5 Generating assets/models/palm_tree.glb...');
  File('assets/models/palm_tree.glb').writeAsBytesSync(_buildPalmTreeGlb());

  stdout.writeln('All CC0 assets generated successfully.');
}

// ---------------------------------------------------------------------------
// 1. Seamless Tileable Sand PBR Texture Generator (aerial_beach_01 profile)
// ---------------------------------------------------------------------------

double _hash2(int x, int y, int seed) {
  var n = (x * 374761393 + y * 668265263 + seed * 1442695041) & 0x7fffffff;
  n = ((n >> 13) ^ n) * 1274126177;
  n = ((n >> 16) ^ n) & 0x7fffffff;
  return n / 0x7fffffff;
}

double _smoothNoise(double u, double v, int period, int seed) {
  final x = u * period;
  final y = v * period;
  final x0 = x.floor();
  final y0 = y.floor();
  final fx = x - x0;
  final fy = y - y0;
  final sx = fx * fx * (3.0 - 2.0 * fx);
  final sy = fy * fy * (3.0 - 2.0 * fy);

  final ix0 = x0 % period;
  final iy0 = y0 % period;
  final ix1 = (x0 + 1) % period;
  final iy1 = (y0 + 1) % period;

  final n00 = _hash2(ix0, iy0, seed);
  final n10 = _hash2(ix1, iy0, seed);
  final n01 = _hash2(ix0, iy1, seed);
  final n11 = _hash2(ix1, iy1, seed);

  final nx0 = n00 + (n10 - n00) * sx;
  final nx1 = n01 + (n11 - n01) * sx;
  return nx0 + (nx1 - nx0) * sy;
}

void _generateSandPbrTextures() {
  const size = 512;
  final heights = Float32List(size * size);
  final albedo = img.Image(width: size, height: size);
  final normal = img.Image(width: size, height: size);
  final roughMetal = img.Image(width: size, height: size);

  for (var y = 0; y < size; y++) {
    final v = y / size;
    for (var x = 0; x < size; x++) {
      final u = x / size;
      // Anisotropic wind-sculpted ripples + multi-scale coral sand grain
      final warp = _smoothNoise(u, v, 6, 101) * 0.12 +
          _smoothNoise(u, v, 14, 202) * 0.05;
      final ripplePhase = (v * 14.0 + u * 2.0 + warp) * math.pi * 2.0;
      // Asymmetric wind ripple profile (sharper crest, wider trough)
      final ripple = 0.5 +
          0.35 * math.sin(ripplePhase) +
          0.12 * math.sin(ripplePhase * 2.0 - 0.6);
      final mediumDune = _smoothNoise(u, v, 10, 303);
      final fineGrain = _smoothNoise(u, v, 64, 404);
      final microSpeck = _hash2(x, y, 505);

      final h = ripple * 0.55 +
          mediumDune * 0.25 +
          fineGrain * 0.12 +
          microSpeck * 0.08;
      heights[y * size + x] = h;

      // Warm Once Islas white-gold coral sand palette
      final crestWarmth = (h - 0.45).clamp(-0.2, 0.3);
      final speckDelta = (microSpeck - 0.5) * 18.0;
      final r = (236 + crestWarmth * 38 + speckDelta).round().clamp(0, 255);
      final g = (221 + crestWarmth * 34 + speckDelta).round().clamp(0, 255);
      final b = (190 + crestWarmth * 26 + speckDelta).round().clamp(0, 255);
      albedo.setPixelRgb(x, y, r, g, b);

      // glTF metallicRoughness: G = roughness (0.80..0.94), B = metallic (0.0), R = AO
      final ao = (230 + ((h - 0.5) * 45)).round().clamp(180, 255);
      final rough = (218 - crestWarmth * 25 + (microSpeck - 0.5) * 16)
          .round()
          .clamp(175, 245);
      roughMetal.setPixelRgb(x, y, ao, rough, 0);
    }
  }

  // Compute OpenGL normal map (+X right, +Y up, +Z out) from seamless heightfield
  const strength = 3.2;
  for (var y = 0; y < size; y++) {
    final ym = (y - 1 + size) % size;
    final yp = (y + 1) % size;
    for (var x = 0; x < size; x++) {
      final xm = (x - 1 + size) % size;
      final xp = (x + 1) % size;
      final dhdx = (heights[y * size + xp] - heights[y * size + xm]) * strength;
      final dhdy = (heights[yp * size + x] - heights[ym * size + x]) * strength;
      final nx = -dhdx;
      final ny = dhdy;
      final nz = 1.0;
      final invLen = 1.0 / math.sqrt(nx * nx + ny * ny + nz * nz);
      final nr = ((nx * invLen * 0.5 + 0.5) * 255).round().clamp(0, 255);
      final ng = ((ny * invLen * 0.5 + 0.5) * 255).round().clamp(0, 255);
      final nb = ((nz * invLen * 0.5 + 0.5) * 255).round().clamp(0, 255);
      normal.setPixelRgb(x, y, nr, ng, nb);
    }
  }

  File('assets/textures/aerial_beach_01_diff_2k.jpg')
      .writeAsBytesSync(img.encodeJpg(albedo, quality: 92));
  File('assets/textures/aerial_beach_01_nor_gl_2k.jpg')
      .writeAsBytesSync(img.encodeJpg(normal, quality: 92));
  File('assets/textures/aerial_beach_01_rough_2k.jpg')
      .writeAsBytesSync(img.encodeJpg(roughMetal, quality: 92));

  // Also generate the vibrant Zamboanga vinta sail stripe texture
  final sailImg = _generateVintaSailTexture();
  File('assets/textures/vinta_sail_albedo.png')
      .writeAsBytesSync(img.encodePng(sailImg));
}

img.Image _generateVintaSailTexture() {
  const w = 512;
  const h = 512;
  final sail = img.Image(width: w, height: h);

  // Traditional Zamboanga vinta vibrant geometric stripe palette
  final palette = <List<int>>[
    [220, 38, 38], // Crimson red
    [250, 204, 21], // Sunburst gold
    [13, 148, 136], // Zamboanga turquoise
    [248, 250, 252], // Crisp white
    [147, 51, 234], // Moro royal violet
    [234, 88, 12], // Deep tangerine
    [22, 163, 74], // Emerald green
    [37, 99, 235], //Cobalt blue
  ];

  for (var y = 0; y < h; y++) {
    final v = y / h;
    for (var x = 0; x < w; x++) {
      final u = x / w;
      // Diagonal geometric bands + woven cloth micro-texture + okir chevron border
      final chevron = (u - 0.5).abs() * 0.35;
      final bandCoord = (v * 9.5 + chevron * 4.0);
      final bandIdx = bandCoord.floor() % palette.length;
      final bandFrac = bandCoord - bandCoord.floor();

      var rgb = palette[bandIdx];
      // Crisp dark-gold divider borders between color bands
      if (bandFrac < 0.045 || bandFrac > 0.955) {
        rgb = [35, 25, 20];
      } else if ((bandIdx == 1 || bandIdx == 4) &&
          bandFrac > 0.35 &&
          bandFrac < 0.65) {
        // Geometric diamond motif along gold & violet bands
        final diamond = ((u * 24.0) % 1.0 - 0.5).abs() +
            (((bandFrac - 0.35) / 0.30) - 0.5).abs();
        if (diamond < 0.42) {
          rgb = [250, 245, 235];
        }
      }

      // Woven canvas warp/weft grain
      final weave = (((x & 3) == 0 ? 1 : -1) + ((y & 3) == 0 ? -1 : 1)) * 4;
      sail.setPixelRgb(
        x,
        y,
        (rgb[0] + weave).clamp(0, 255),
        (rgb[1] + weave).clamp(0, 255),
        (rgb[2] + weave).clamp(0, 255),
      );
    }
  }
  return sail;
}

// ---------------------------------------------------------------------------
// Minimal Binary glTF 2.0 (.glb) Builder
// ---------------------------------------------------------------------------

class _GlbPart {
  _GlbPart({
    required this.name,
    required this.baseColor,
    this.roughness = 0.75,
    this.doubleSided = false,
    this.pngTextureBytes,
  });

  final String name;
  final List<double> baseColor; // [r, g, b, a]
  final double roughness;
  final double metallic = 0.0;
  final bool doubleSided;
  final Uint8List? pngTextureBytes;

  final List<double> positions = [];
  final List<double> normals = [];
  final List<double> uvs = [];
  final List<int> indices = [];

  int addVertex(vm.Vector3 p, vm.Vector3 n, [vm.Vector2? uv]) {
    final idx = positions.length ~/ 3;
    positions.addAll([p.x, p.y, p.z]);
    final nn = n.normalized();
    normals.addAll([nn.x, nn.y, nn.z]);
    uvs.addAll([uv?.x ?? 0.0, uv?.y ?? 0.0]);
    return idx;
  }

  void addTriangle(int a, int b, int c) {
    indices.addAll([a, b, c]);
  }

  void addQuad(
    vm.Vector3 p0,
    vm.Vector3 p1,
    vm.Vector3 p2,
    vm.Vector3 p3, {
    vm.Vector2? uv0,
    vm.Vector2? uv1,
    vm.Vector2? uv2,
    vm.Vector2? uv3,
  }) {
    final e1 = p1 - p0;
    final e2 = p3 - p0;
    var n = e1.cross(e2);
    if (n.length2 < 1e-10) {
      n = vm.Vector3(0, 1, 0);
    } else {
      n.normalize();
    }
    final i0 = addVertex(p0, n, uv0 ?? vm.Vector2(0, 0));
    final i1 = addVertex(p1, n, uv1 ?? vm.Vector2(1, 0));
    final i2 = addVertex(p2, n, uv2 ?? vm.Vector2(1, 1));
    final i3 = addVertex(p3, n, uv3 ?? vm.Vector2(0, 1));
    addTriangle(i0, i1, i2);
    addTriangle(i0, i2, i3);
  }

  void addBox(vm.Vector3 center, vm.Vector3 size) {
    final hx = size.x * 0.5;
    final hy = size.y * 0.5;
    final hz = size.z * 0.5;
    final c = center;

    // +Y top
    addQuad(
      vm.Vector3(c.x - hx, c.y + hy, c.z - hz),
      vm.Vector3(c.x - hx, c.y + hy, c.z + hz),
      vm.Vector3(c.x + hx, c.y + hy, c.z + hz),
      vm.Vector3(c.x + hx, c.y + hy, c.z - hz),
    );
    // -Y bottom
    addQuad(
      vm.Vector3(c.x - hx, c.y - hy, c.z + hz),
      vm.Vector3(c.x - hx, c.y - hy, c.z - hz),
      vm.Vector3(c.x + hx, c.y - hy, c.z - hz),
      vm.Vector3(c.x + hx, c.y - hy, c.z + hz),
    );
    // +Z front
    addQuad(
      vm.Vector3(c.x - hx, c.y - hy, c.z + hz),
      vm.Vector3(c.x + hx, c.y - hy, c.z + hz),
      vm.Vector3(c.x + hx, c.y + hy, c.z + hz),
      vm.Vector3(c.x - hx, c.y + hy, c.z + hz),
    );
    // -Z back
    addQuad(
      vm.Vector3(c.x + hx, c.y - hy, c.z - hz),
      vm.Vector3(c.x - hx, c.y - hy, c.z - hz),
      vm.Vector3(c.x - hx, c.y + hy, c.z - hz),
      vm.Vector3(c.x + hx, c.y + hy, c.z - hz),
    );
    // +X right
    addQuad(
      vm.Vector3(c.x + hx, c.y - hy, c.z + hz),
      vm.Vector3(c.x + hx, c.y - hy, c.z - hz),
      vm.Vector3(c.x + hx, c.y + hy, c.z - hz),
      vm.Vector3(c.x + hx, c.y + hy, c.z + hz),
    );
    // -X left
    addQuad(
      vm.Vector3(c.x - hx, c.y - hy, c.z - hz),
      vm.Vector3(c.x - hx, c.y - hy, c.z + hz),
      vm.Vector3(c.x - hx, c.y + hy, c.z + hz),
      vm.Vector3(c.x - hx, c.y + hy, c.z - hz),
    );
  }

  void addCylinderBetween(
    vm.Vector3 start,
    vm.Vector3 end,
    double radiusStart,
    double radiusEnd, {
    int segments = 10,
  }) {
    final axis = end - start;
    final len = axis.length;
    if (len < 1e-6) return;
    final dir = axis / len;
    final arbitrary =
        dir.y.abs() < 0.9 ? vm.Vector3(0, 1, 0) : vm.Vector3(1, 0, 0);
    final right = arbitrary.cross(dir).normalized();
    final up = dir.cross(right).normalized();

    for (var i = 0; i < segments; i++) {
      final a0 = (i / segments) * math.pi * 2.0;
      final a1 = ((i + 1) / segments) * math.pi * 2.0;
      final n0 = right * math.cos(a0) + up * math.sin(a0);
      final n1 = right * math.cos(a1) + up * math.sin(a1);

      final p00 = start + n0 * radiusStart;
      final p10 = start + n1 * radiusStart;
      final p11 = end + n1 * radiusEnd;
      final p01 = end + n0 * radiusEnd;

      final i0 = addVertex(p00, n0, vm.Vector2(i / segments, 0));
      final i1 = addVertex(p10, n1, vm.Vector2((i + 1) / segments, 0));
      final i2 = addVertex(p11, n1, vm.Vector2((i + 1) / segments, 1));
      final i3 = addVertex(p01, n0, vm.Vector2(i / segments, 1));
      addTriangle(i0, i1, i2);
      addTriangle(i0, i2, i3);
    }
  }
}

Uint8List _encodeGlb(List<_GlbPart> parts) {
  final binBuilder = BytesBuilder(copy: false);
  final bufferViews = <Map<String, Object?>>[];
  final accessors = <Map<String, Object?>>[];
  final materials = <Map<String, Object?>>[];
  final meshes = <Map<String, Object?>>[];
  final nodes = <Map<String, Object?>>[];
  final textures = <Map<String, Object?>>[];
  final images = <Map<String, Object?>>[];
  final samplers = <Map<String, Object?>>[
    {
      'magFilter': 9729, // LINEAR
      'minFilter': 9987, // LINEAR_MIPMAP_LINEAR
      'wrapS': 10497, // REPEAT
      'wrapT': 10497,
    },
  ];

  void align4() {
    final rem = binBuilder.length % 4;
    if (rem != 0) {
      binBuilder.add(Uint8List(4 - rem));
    }
  }

  int addBufferView(Uint8List bytes, {int? target}) {
    align4();
    final offset = binBuilder.length;
    binBuilder.add(bytes);
    final view = <String, Object?>{
      'buffer': 0,
      'byteOffset': offset,
      'byteLength': bytes.length,
    };
    if (target != null) view['target'] = target;
    bufferViews.add(view);
    return bufferViews.length - 1;
  }

  for (var pIdx = 0; pIdx < parts.length; pIdx++) {
    final part = parts[pIdx];
    final vertexCount = part.positions.length ~/ 3;

    // Positions
    final posFloats = Float32List.fromList(part.positions);
    var minX = double.infinity, minY = double.infinity, minZ = double.infinity;
    var maxX = -double.infinity,
        maxY = -double.infinity,
        maxZ = -double.infinity;
    for (var i = 0; i < part.positions.length; i += 3) {
      final x = part.positions[i];
      final y = part.positions[i + 1];
      final z = part.positions[i + 2];
      if (x < minX) minX = x;
      if (y < minY) minY = y;
      if (z < minZ) minZ = z;
      if (x > maxX) maxX = x;
      if (y > maxY) maxY = y;
      if (z > maxZ) maxZ = z;
    }
    final posView = addBufferView(
      posFloats.buffer.asUint8List(),
      target: 34962,
    );
    final posAcc = accessors.length;
    accessors.add({
      'bufferView': posView,
      'componentType': 5126, // FLOAT
      'count': vertexCount,
      'type': 'VEC3',
      'min': [minX, minY, minZ],
      'max': [maxX, maxY, maxZ],
    });

    // Normals
    final normFloats = Float32List.fromList(part.normals);
    final normView = addBufferView(
      normFloats.buffer.asUint8List(),
      target: 34962,
    );
    final normAcc = accessors.length;
    accessors.add({
      'bufferView': normView,
      'componentType': 5126,
      'count': vertexCount,
      'type': 'VEC3',
    });

    // UVs
    final uvFloats = Float32List.fromList(part.uvs);
    final uvView = addBufferView(
      uvFloats.buffer.asUint8List(),
      target: 34962,
    );
    final uvAcc = accessors.length;
    accessors.add({
      'bufferView': uvView,
      'componentType': 5126,
      'count': vertexCount,
      'type': 'VEC2',
    });

    // Indices (Uint16)
    final idxUint16 = Uint16List.fromList(part.indices);
    final idxView = addBufferView(
      idxUint16.buffer.asUint8List(),
      target: 34963,
    );
    final idxAcc = accessors.length;
    accessors.add({
      'bufferView': idxView,
      'componentType': 5123, // UNSIGNED_SHORT
      'count': part.indices.length,
      'type': 'SCALAR',
    });

    final pbr = <String, Object?>{
      'baseColorFactor': part.baseColor,
      'metallicFactor': part.metallic,
      'roughnessFactor': part.roughness,
    };

    if (part.pngTextureBytes != null) {
      final imgView = addBufferView(part.pngTextureBytes!);
      final imgIdx = images.length;
      images.add({
        'bufferView': imgView,
        'mimeType': 'image/png',
      });
      final texIdx = textures.length;
      textures.add({
        'sampler': 0,
        'source': imgIdx,
      });
      pbr['baseColorTexture'] = {'index': texIdx};
    }

    final matIdx = materials.length;
    materials.add({
      'name': '${part.name}_mat',
      'pbrMetallicRoughness': pbr,
      'doubleSided': part.doubleSided,
    });

    final meshIdx = meshes.length;
    meshes.add({
      'name': '${part.name}_mesh',
      'primitives': [
        {
          'attributes': {
            'POSITION': posAcc,
            'NORMAL': normAcc,
            'TEXCOORD_0': uvAcc,
          },
          'indices': idxAcc,
          'material': matIdx,
        },
      ],
    });

    nodes.add({
      'name': part.name,
      'mesh': meshIdx,
    });
  }

  align4();
  final binBytes = binBuilder.toBytes();

  final gltf = <String, Object?>{
    'asset': {'version': '2.0', 'generator': 'OnceIslasAssetGenerator'},
    'scene': 0,
    'scenes': [
      {
        'name': 'Scene',
        'nodes': [for (var i = 0; i < nodes.length; i++) i],
      },
    ],
    'nodes': nodes,
    'meshes': meshes,
    'materials': materials,
    'accessors': accessors,
    'bufferViews': bufferViews,
    'buffers': [
      {'byteLength': binBytes.length},
    ],
    if (textures.isNotEmpty) 'textures': textures,
    if (images.isNotEmpty) 'images': images,
    if (textures.isNotEmpty) 'samplers': samplers,
  };

  var jsonBytes = Uint8List.fromList(utf8.encode(jsonEncode(gltf)));
  final jsonPad = (4 - (jsonBytes.length % 4)) % 4;
  if (jsonPad > 0) {
    final padded = Uint8List(jsonBytes.length + jsonPad);
    padded.setAll(0, jsonBytes);
    for (var i = jsonBytes.length; i < padded.length; i++) {
      padded[i] = 0x20; // space padding per glTF spec
    }
    jsonBytes = padded;
  }

  final totalLength = 12 + 8 + jsonBytes.length + 8 + binBytes.length;
  final out = ByteData(totalLength);
  out.setUint32(0, 0x46546C67, Endian.little); // 'glTF'
  out.setUint32(4, 2, Endian.little); // version 2
  out.setUint32(8, totalLength, Endian.little);

  // JSON chunk
  out.setUint32(12, jsonBytes.length, Endian.little);
  out.setUint32(16, 0x4E4F534A, Endian.little); // 'JSON'
  final outBytes = out.buffer.asUint8List();
  outBytes.setRange(20, 20 + jsonBytes.length, jsonBytes);

  // BIN chunk
  final binHeaderOffset = 20 + jsonBytes.length;
  out.setUint32(binHeaderOffset, binBytes.length, Endian.little);
  out.setUint32(binHeaderOffset + 4, 0x004E4942, Endian.little); // 'BIN\0'
  outBytes.setRange(
    binHeaderOffset + 8,
    binHeaderOffset + 8 + binBytes.length,
    binBytes,
  );
  return outBytes;
}

// ---------------------------------------------------------------------------
// 2. Vinta Outrigger Sailboat (.glb) — Oriented along +Z forward
// ---------------------------------------------------------------------------

Uint8List _buildVintaGlb() {
  final hull = _GlbPart(
    name: 'vinta_hull',
    baseColor: [0.34, 0.19, 0.09, 1.0],
    roughness: 0.65,
    doubleSided: true,
  );
  final bamboo = _GlbPart(
    name: 'vinta_outriggers',
    baseColor: [0.76, 0.64, 0.36, 1.0],
    roughness: 0.55,
  );
  final trim = _GlbPart(
    name: 'vinta_trim',
    baseColor: [0.85, 0.68, 0.18, 1.0],
    roughness: 0.45,
  );
  final sailPng = File('assets/textures/vinta_sail_albedo.png').readAsBytesSync();
  final sail = _GlbPart(
    name: 'vinta_sail',
    baseColor: [1.0, 1.0, 1.0, 1.0],
    roughness: 0.80,
    doubleSided: true,
    pngTextureBytes: sailPng,
  );

  // Carved double-ended hull along Z in [-3.4, +3.4]
  const stations = 16;
  for (var i = 0; i < stations; i++) {
    final t0 = i / stations;
    final t1 = (i + 1) / stations;
    final z0 = -3.4 + t0 * 6.8;
    final z1 = -3.4 + t1 * 6.8;

    // Taper width to sharp bow (+Z) and stern (-Z) with upturned tips
    final s0 = math.sin(t0 * math.pi);
    final s1 = math.sin(t1 * math.pi);
    final w0 = 0.58 * math.pow(s0, 0.75).toDouble();
    final w1 = 0.58 * math.pow(s1, 0.75).toDouble();
    final keel0 = -0.28 * s0 + 0.25 * math.pow(1.0 - s0, 2.0);
    final keel1 = -0.28 * s1 + 0.25 * math.pow(1.0 - s1, 2.0);
    final gunwale0 = 0.38 + 0.32 * math.pow(1.0 - s0, 2.2);
    final gunwale1 = 0.38 + 0.32 * math.pow(1.0 - s1, 2.2);

    // Starboard (-X) and Port (+X) bottom hull planks + upper flare planks
    final k0 = vm.Vector3(0.0, keel0, z0);
    final k1 = vm.Vector3(0.0, keel1, z1);
    final chineL0 = vm.Vector3(w0 * 0.72, (keel0 + gunwale0) * 0.35, z0);
    final chineL1 = vm.Vector3(w1 * 0.72, (keel1 + gunwale1) * 0.35, z1);
    final chineR0 = vm.Vector3(-w0 * 0.72, (keel0 + gunwale0) * 0.35, z0);
    final chineR1 = vm.Vector3(-w1 * 0.72, (keel1 + gunwale1) * 0.35, z1);
    final gunL0 = vm.Vector3(w0, gunwale0, z0);
    final gunL1 = vm.Vector3(w1, gunwale1, z1);
    final gunR0 = vm.Vector3(-w0, gunwale0, z0);
    final gunR1 = vm.Vector3(-w1, gunwale1, z1);

    hull.addQuad(k0, k1, chineL1, chineL0);
    hull.addQuad(chineL0, chineL1, gunL1, gunL0);
    hull.addQuad(k1, k0, chineR0, chineR1);
    hull.addQuad(chineR1, chineR0, gunR0, gunR1);

    // Inner deck planks
    if (i >= 2 && i <= stations - 3) {
      hull.addQuad(
        vm.Vector3(-w0 * 0.75, 0.14, z0),
        vm.Vector3(w0 * 0.75, 0.14, z0),
        vm.Vector3(w1 * 0.75, 0.14, z1),
        vm.Vector3(-w1 * 0.75, 0.14, z1),
      );
    }
  }

  // Carved okir bow/stern finials & thwarts
  trim.addBox(vm.Vector3(0, 0.70, 3.45), vm.Vector3(0.08, 0.28, 0.38));
  trim.addBox(vm.Vector3(0, 0.68, -3.45), vm.Vector3(0.08, 0.25, 0.35));
  for (final zSeat in [-1.8, -0.4, 1.2]) {
    hull.addBox(vm.Vector3(0, 0.34, zSeat), vm.Vector3(0.96, 0.06, 0.32));
  }

  // Dual bamboo katig (outrigger floats) at X = -2.15 and X = +2.15
  for (final side in [-1.0, 1.0]) {
    final xFloat = side * 2.15;
    bamboo.addCylinderBetween(
      vm.Vector3(xFloat, 0.04, -2.5),
      vm.Vector3(xFloat, 0.04, 2.3),
      0.085,
      0.085,
      segments: 10,
    );
    // Upturned bamboo float bow tip
    bamboo.addCylinderBetween(
      vm.Vector3(xFloat, 0.04, 2.3),
      vm.Vector3(xFloat, 0.26, 2.85),
      0.085,
      0.03,
      segments: 8,
    );
  }

  // Two transverse bamboo batangan crossbeams at Z = -1.35 and Z = +1.15
  for (final zBeam in [-1.35, 1.15]) {
    bamboo.addCylinderBetween(
      vm.Vector3(-1.85, 0.42, zBeam),
      vm.Vector3(1.85, 0.42, zBeam),
      0.055,
      0.055,
      segments: 8,
    );
    for (final side in [-1.0, 1.0]) {
      bamboo.addCylinderBetween(
        vm.Vector3(side * 1.85, 0.42, zBeam),
        vm.Vector3(side * 2.15, 0.06, zBeam),
        0.045,
        0.04,
        segments: 8,
      );
    }
  }

  // Mast, upper yard, and lower boom (placed slightly forward of center so player has clear view)
  final mastBase = vm.Vector3(0.0, 0.14, 0.65);
  final mastTop = vm.Vector3(0.0, 4.65, 0.85);
  bamboo.addCylinderBetween(mastBase, mastTop, 0.065, 0.045, segments: 10);

  final yardAft = vm.Vector3(-0.15, 3.85, -1.65);
  final yardFwd = vm.Vector3(0.10, 4.95, 2.45);
  final boomAft = vm.Vector3(-0.10, 1.45, -1.55);
  final boomFwd = vm.Vector3(0.08, 1.85, 2.25);
  bamboo.addCylinderBetween(yardAft, yardFwd, 0.04, 0.035, segments: 8);
  bamboo.addCylinderBetween(boomAft, boomFwd, 0.04, 0.035, segments: 8);

  // Billowing multicolored geometric lug sail (8x8 grid with wind belly towards +X)
  const cols = 8;
  const rows = 8;
  final gridIndices = List.generate(rows + 1, (_) => List.filled(cols + 1, 0));

  for (var r = 0; r <= rows; r++) {
    final v = r / rows; // 0 = bottom boom, 1 = top yard
    for (var c = 0; c <= cols; c++) {
      final u = c / cols; // 0 = aft, 1 = forward
      final bottomPos = boomAft + (boomFwd - boomAft) * u;
      final topPos = yardAft + (yardFwd - yardAft) * u;
      final basePos = bottomPos + (topPos - bottomPos) * v;

      // Full wind belly curvature
      final belly = math.sin(u * math.pi) * math.sin(v * math.pi) * 0.58;
      final pos = basePos + vm.Vector3(belly, 0.0, 0.05 * belly);
      final n = vm.Vector3(
        1.0,
        -0.15 * math.cos(v * math.pi),
        -0.35 * math.cos(u * math.pi),
      ).normalized();
      gridIndices[r][c] = sail.addVertex(pos, n, vm.Vector2(u, 1.0 - v));
    }
  }
  for (var r = 0; r < rows; r++) {
    for (var c = 0; c < cols; c++) {
      final i00 = gridIndices[r][c];
      final i10 = gridIndices[r][c + 1];
      final i01 = gridIndices[r + 1][c];
      final i11 = gridIndices[r + 1][c + 1];
      sail.addTriangle(i00, i10, i11);
      sail.addTriangle(i00, i11, i01);
    }
  }

  return _encodeGlb([hull, bamboo, trim, sail]);
}

// ---------------------------------------------------------------------------
// 3. Nipa Hut (Bahay Kubo) (.glb)
// ---------------------------------------------------------------------------

Uint8List _buildNipaHutGlb() {
  final bamboo = _GlbPart(
    name: 'hut_bamboo',
    baseColor: [0.68, 0.56, 0.32, 1.0],
    roughness: 0.65,
  );
  final walls = _GlbPart(
    name: 'hut_walls',
    baseColor: [0.58, 0.44, 0.24, 1.0],
    roughness: 0.85,
  );
  final roof = _GlbPart(
    name: 'hut_thatch_roof',
    baseColor: [0.46, 0.36, 0.18, 1.0],
    roughness: 0.95,
    doubleSided: true,
  );

  // 4 corner bamboo stilts + 2 mid stilts
  for (final x in [-1.8, 1.8]) {
    for (final z in [-1.8, 1.8]) {
      bamboo.addCylinderBetween(
        vm.Vector3(x, -0.4, z),
        vm.Vector3(x, 2.7, z),
        0.11,
        0.10,
        segments: 8,
      );
    }
  }

  // Raised floor platform at Y = 0.85 (no coplanar faces with posts)
  bamboo.addBox(vm.Vector3(0, 0.85, 0), vm.Vector3(3.4, 0.12, 3.4));
  // Front entry bamboo steps at +Z
  for (var s = 0; s < 3; s++) {
    bamboo.addBox(
      vm.Vector3(0, 0.22 + s * 0.26, 2.25 - s * 0.22),
      vm.Vector3(0.95, 0.06, 0.18),
    );
  }

  // Woven sawali walls (inset slightly so stilts frame the corners cleanly)
  walls.addBox(vm.Vector3(0, 1.78, -1.68), vm.Vector3(3.32, 1.74, 0.08));
  walls.addBox(vm.Vector3(-1.68, 1.78, 0), vm.Vector3(0.08, 1.74, 3.20));
  walls.addBox(vm.Vector3(1.68, 1.78, 0), vm.Vector3(0.08, 1.74, 3.20));
  // Front wall panels framing a central doorway
  walls.addBox(vm.Vector3(-1.12, 1.78, 1.68), vm.Vector3(1.08, 1.74, 0.08));
  walls.addBox(vm.Vector3(1.12, 1.78, 1.68), vm.Vector3(1.08, 1.74, 0.08));

  // Hip thatched nipa roof overhanging the eaves
  const eaveX = 2.55;
  const eaveZ = 2.55;
  const eaveY = 2.58;
  const ridgeX = 0.95;
  const ridgeY = 4.15;

  final nw = vm.Vector3(-eaveX, eaveY, -eaveZ);
  final ne = vm.Vector3(eaveX, eaveY, -eaveZ);
  final se = vm.Vector3(eaveX, eaveY, eaveZ);
  final sw = vm.Vector3(-eaveX, eaveY, eaveZ);
  final rW = vm.Vector3(-ridgeX, ridgeY, 0.0);
  final rE = vm.Vector3(ridgeX, ridgeY, 0.0);

  roof.addQuad(sw, se, rE, rW);
  roof.addQuad(ne, nw, rW, rE);
  roof.addQuad(nw, sw, rW, rW);
  roof.addQuad(se, ne, rE, rE);

  return _encodeGlb([bamboo, walls, roof]);
}

// ---------------------------------------------------------------------------
// 4. Modular Wooden Jetty (.glb) — Extending from Z = 0 to Z = -16m
// ---------------------------------------------------------------------------

Uint8List _buildWoodenJettyGlb() {
  final planks = _GlbPart(
    name: 'jetty_planks',
    baseColor: [0.48, 0.36, 0.24, 1.0],
    roughness: 0.85,
  );
  final pilings = _GlbPart(
    name: 'jetty_pilings',
    baseColor: [0.32, 0.23, 0.15, 1.0],
    roughness: 0.90,
  );

  // Support pilings every 2.5m along a 15m pier (local Z from 0 to -15.0)
  for (var i = 0; i <= 6; i++) {
    final z = -i * 2.5;
    for (final x in [-1.15, 1.15]) {
      pilings.addCylinderBetween(
        vm.Vector3(x, -2.6, z),
        vm.Vector3(x, 1.35, z),
        0.13,
        0.12,
        segments: 8,
      );
    }
    // Cross-bearer beam below deck (Y = 0.72)
    pilings.addBox(vm.Vector3(0, 0.72, z), vm.Vector3(2.15, 0.14, 0.16));
  }

  // Longitudinal stringers at Y = 0.85
  for (final x in [-0.82, 0.0, 0.82]) {
    pilings.addBox(vm.Vector3(x, 0.85, -7.5), vm.Vector3(0.12, 0.12, 15.2));
  }

  // Individual deck planks at Y = 0.96 with 4cm gaps so zero faces overlap
  const numPlanks = 48;
  const plankPitch = 15.0 / numPlanks;
  for (var i = 0; i < numPlanks; i++) {
    final z = -i * plankPitch - plankPitch * 0.5;
    planks.addBox(
      vm.Vector3(0, 0.96, z),
      vm.Vector3(2.10, 0.08, plankPitch - 0.04),
    );
  }

  return _encodeGlb([planks, pilings]);
}

// ---------------------------------------------------------------------------
// 5. Coconut Palm Tree (.glb)
// ---------------------------------------------------------------------------

Uint8List _buildPalmTreeGlb() {
  final trunk = _GlbPart(
    name: 'palm_trunk',
    baseColor: [0.46, 0.36, 0.25, 1.0],
    roughness: 0.88,
  );
  final fronds = _GlbPart(
    name: 'palm_fronds',
    baseColor: [0.18, 0.52, 0.16, 1.0],
    roughness: 0.65,
    doubleSided: true,
  );
  final coconuts = _GlbPart(
    name: 'palm_coconuts',
    baseColor: [0.34, 0.24, 0.10, 1.0],
    roughness: 0.70,
  );

  // Curved segmented trunk up to 6.8m
  const trunkSegs = 10;
  var prev = vm.Vector3(0, -0.3, 0);
  var prevR = 0.28;
  for (var i = 1; i <= trunkSegs; i++) {
    final t = i / trunkSegs;
    final y = t * 6.8;
    final curveX = math.sin(t * math.pi * 0.65) * 0.85;
    final curveZ = (1.0 - math.cos(t * math.pi * 0.5)) * 0.45;
    final curr = vm.Vector3(curveX, y, curveZ);
    final currR = 0.28 * (1.0 - 0.52 * t);
    trunk.addCylinderBetween(prev, curr, prevR, currR, segments: 9);
    prev = curr;
    prevR = currR;
  }

  final crown = prev;

  // 4 coconuts clustered under the crown
  for (var c = 0; c < 4; c++) {
    final a = c * math.pi * 0.5 + 0.3;
    final cPos = crown + vm.Vector3(math.cos(a) * 0.22, -0.18, math.sin(a) * 0.22);
    coconuts.addBox(cPos, vm.Vector3(0.22, 0.24, 0.22));
  }

  // 9 arching pinnate palm fronds radiating from the crown
  const numFronds = 9;
  for (var f = 0; f < numFronds; f++) {
    final azimuth = (f / numFronds) * math.pi * 2.0;
    final tierLift = (f % 2 == 0) ? 0.32 : 0.08;
    final dirX = math.cos(azimuth);
    final dirZ = math.sin(azimuth);
    final sideX = -dirZ;
    final sideZ = dirX;

    const archSteps = 6;
    const frondLen = 3.1;
    for (var s = 0; s < archSteps; s++) {
      final t0 = s / archSteps;
      final t1 = (s + 1) / archSteps;

      vm.Vector3 spineAt(double t) {
        final r = t * frondLen;
        final archY = math.sin(t * math.pi * 0.78) * (0.95 + tierLift) -
            t * t * 1.15;
        return crown + vm.Vector3(dirX * r, archY, dirZ * r);
      }

      final p0 = spineAt(t0);
      final p1 = spineAt(t1);
      final w0 = 0.52 * math.sin((t0 * 0.85 + 0.15) * math.pi);
      final w1 = 0.52 * math.sin((t1 * 0.85 + 0.15) * math.pi);
      final droop0 = w0 * 0.42;
      final droop1 = w1 * 0.42;

      final l0 = p0 + vm.Vector3(sideX * w0, -droop0, sideZ * w0);
      final l1 = p1 + vm.Vector3(sideX * w1, -droop1, sideZ * w1);
      final r0 = p0 + vm.Vector3(-sideX * w0, -droop0, -sideZ * w0);
      final r1 = p1 + vm.Vector3(-sideX * w1, -droop1, -sideZ * w1);

      fronds.addQuad(p0, p1, l1, l0);
      fronds.addQuad(r0, r1, p1, p0);
    }
  }

  return _encodeGlb([trunk, coconuts, fronds]);
}
