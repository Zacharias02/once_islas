import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import 'banner_plane_geometry.dart';
import 'raw_mesh.dart';

/// A vintage biplane in Google colours towing a banner that reads
/// "Google DevFest ZamPen 2026" on a looping flight around the archipelago.
class BannerPlane {
  static const String bannerLine1 = 'Google DevFest';
  static const String bannerLine2 = 'ZamPen 2026';

  /// Plane and banner are enlarged so they stay readable from the ground.
  static const double planeScale = 1.6;

  // Flight loop around (and through) the archipelago
  static const double _cx = 50.0;
  static const double _cz = -230.0;
  static const double _a = 470.0;
  static const double _b = 330.0;

  BannerPlane({
    required this.id,
    this.startPhase = 0.4,
    this.direction = 1.0,
    this.altitude = 75.0,
    this.altitudeSwing = 10.0,
    this.loopScale = 1.0,
    this.speed = 38.0,
  });

  /// Distinguishes the node names when several planes are in the scene.
  final int id;

  /// Where on the loop the plane starts (radians).
  final double startPhase;

  /// `1` flies the loop one way, `-1` the other.
  final double direction;

  /// Cruise altitude band centre and swing (metres above the sea).
  final double altitude;
  final double altitudeSwing;

  /// Scales the loop so each plane flies a different route.
  final double loopScale;

  /// Cruise speed in metres per second.
  final double speed;

  Node? root;
  Node? _propeller;
  MeshGeometry? _clothGeo;
  List<int>? _clothIndices;

  late double _phi = startPhase;
  double _roll = 0.0;
  double _pitch = 0.0;
  double _propAngle = 0.0;
  bool _ready = false;

  bool get isReady => _ready;

  // Scripted pose (used by the cinematic montage): while set, the plane holds
  // this position/heading instead of following its loop.
  vm.Vector3? _scriptPos;
  double _scriptHeading = 0.0;

  /// Flies the plane through [position] with [heading] (radians, `atan2(x, z)`).
  void setScript(vm.Vector3 position, double heading) {
    _scriptPos = position.clone();
    _scriptHeading = heading;
  }

  /// Returns the plane to its normal flight loop.
  void clearScript() => _scriptPos = null;

  bool get isScripted => _scriptPos != null;

  /// Current world position of the plane (for radars / debugging).
  vm.Vector3 get position => root?.position.clone() ?? vm.Vector3.zero();

  // Google brand colours (sRGB) -> linear material factors
  static const int googleBlue = 0xFF4285F4;
  static const int googleRed = 0xFFEA4335;
  static const int googleYellow = 0xFFFBBC05;
  static const int googleGreen = 0xFF34A853;

  static vm.Vector4 _linear(int argb, [double scale = 1.0]) {
    double c(int shift) =>
        math.pow(((argb >> shift) & 0xFF) / 255.0, 2.2).toDouble() * scale;
    return vm.Vector4(c(16), c(8), c(0), 1.0);
  }

  PhysicallyBasedMaterial _paint(int argb) {
    final base = _linear(argb);
    return PhysicallyBasedMaterial()
      ..baseColorFactor = base
      ..emissiveFactor = vm.Vector4(base.x * 0.45, base.y * 0.45, base.z * 0.45, 1.0)
      ..roughnessFactor = 0.5
      ..metallicFactor = 0.0
      ..doubleSided = true;
  }

  Node _part(String name, RawMesh raw, PhysicallyBasedMaterial material) {
    final data = MeshData.build(
      positions: raw.positionArray,
      normals: raw.normalArray,
      indices: raw.indices,
    );
    return Node(
      name: name,
      mesh: Mesh(MeshGeometry.fromMeshData(data), material),
    )
      ..frustumCulled = false
      ..shadowCastingMode = ShadowCastingMode.off;
  }

  /// Builds the plane + banner and adds them to [scene].
  Future<void> attach(Scene scene) async {
    final plane = BannerPlaneGeometry.buildPlane();
    final node = Node(name: 'banner_plane_$id')
      ..add(_part('plane_fuselage', plane.red, _paint(googleRed)))
      ..add(_part('plane_top_wing', plane.yellow, _paint(googleYellow)))
      ..add(_part('plane_bottom_wing', plane.blue, _paint(googleBlue)))
      ..add(_part('plane_tail', plane.green, _paint(googleGreen)))
      ..add(
        _part(
          'plane_details',
          plane.dark,
          PhysicallyBasedMaterial()
            ..baseColorFactor = vm.Vector4(0.03, 0.03, 0.035, 1.0)
            ..roughnessFactor = 0.7
            ..metallicFactor = 0.0
            ..doubleSided = true,
        ),
      );

    final prop = _part(
      'plane_propeller',
      plane.propeller,
      PhysicallyBasedMaterial()
        ..baseColorFactor = vm.Vector4(0.12, 0.07, 0.04, 1.0)
        ..roughnessFactor = 0.6
        ..metallicFactor = 0.0
        ..doubleSided = true,
    )..position = vm.Vector3(0.0, 0.0, BannerPlaneGeometry.propZ);
    node.add(prop);
    _propeller = prop;

    // Banner cloth (two layers so the text reads correctly from both sides)
    final texture = await (_sharedTexture ??= _buildBannerTexture());
    final cloth = BannerPlaneGeometry.buildCloth(0.0);
    _clothIndices = cloth.indices;
    final data = MeshData.build(
      positions: cloth.positions,
      normals: cloth.normals,
      texCoords: cloth.uvs,
      indices: cloth.indices,
    );
    final geo = MeshGeometry.fromMeshData(
      data,
      storage: GeometryStorage.updatable,
    );
    _clothGeo = geo;
    final clothMat = PhysicallyBasedMaterial(
      baseColorTexture: texture,
      emissiveTexture: texture,
    )
      ..baseColorFactor = vm.Vector4(1.0, 1.0, 1.0, 1.0)
      ..emissiveFactor = vm.Vector4(0.55, 0.55, 0.55, 1.0)
      ..roughnessFactor = 0.9
      ..metallicFactor = 0.0
      ..doubleSided = false;
    node.add(
      Node(name: 'plane_banner', mesh: Mesh(geo, clothMat))
        ..frustumCulled = false
        ..shadowCastingMode = ShadowCastingMode.off,
    );

    root = node;
    scene.add(node);
    update(0.0, 0.0);
    _ready = true;
  }

  static Future<Texture2D>? _sharedTexture;

  // ---------------------------------------------------------------------
  // Banner texture: white cloth, Google-colour lettering and edge stripes
  // ---------------------------------------------------------------------
  static Future<Texture2D> _buildBannerTexture() async {
    const w = 2048;
    const h = 472;
    final rect = ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble());
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder, rect);

    canvas.drawRect(
      rect,
      ui.Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Color(0xFFFFFFFF), Color(0xFFF1F3F4)],
        ).createShader(rect),
    );

    // Google-colour stripes along the top and bottom edges
    const palette = <Color>[
      Color(googleBlue),
      Color(googleRed),
      Color(googleYellow),
      Color(googleGreen),
    ];
    const segments = 32;
    for (var k = 0; k < segments; k++) {
      final paint = ui.Paint()..color = palette[k % 4];
      final x0 = w * k / segments;
      final x1 = w * (k + 1) / segments;
      canvas.drawRect(ui.Rect.fromLTRB(x0, 0, x1, 16), paint);
      canvas.drawRect(ui.Rect.fromLTRB(x0, h - 16.0, x1, h.toDouble()), paint);
    }

    // Lettering, coloured like the Google logo: blue, red, yellow, blue, green, red...
    const logoOrder = <Color>[
      Color(googleBlue),
      Color(googleRed),
      Color(googleYellow),
      Color(googleBlue),
      Color(googleGreen),
      Color(googleRed),
    ];
    var letterIndex = 0;
    TextPainter line(String text, double fontSize) {
      final spans = <TextSpan>[];
      for (final rune in text.runes) {
        final ch = String.fromCharCode(rune);
        final isLetter = ch.trim().isNotEmpty;
        spans.add(
          TextSpan(
            text: ch,
            style: TextStyle(
              color: isLetter ? logoOrder[letterIndex % logoOrder.length] : null,
            ),
          ),
        );
        if (isLetter) letterIndex++;
      }
      final painter = TextPainter(
        text: TextSpan(
          children: spans,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w800,
            letterSpacing: fontSize * 0.02,
            fontFamilyFallback: const <String>[
              'Arial Rounded MT Bold',
              'Helvetica Neue',
              'Arial',
            ],
            height: 1.0,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      return painter;
    }

    var fontSize = 200.0;
    var first = line(bannerLine1, fontSize);
    final fit = (w * 0.88) / first.width;
    if (fit < 1.0) {
      fontSize *= fit;
    }
    letterIndex = 0;
    first = line(bannerLine1, fontSize);
    final second = line(bannerLine2, fontSize);
    final total = first.height + second.height;
    final y0 = (h - total) / 2.0;
    first.paint(canvas, ui.Offset((w - first.width) / 2.0, y0));
    second.paint(canvas, ui.Offset((w - second.width) / 2.0, y0 + first.height));

    final picture = recorder.endRecording();
    final image = await picture.toImage(w, h);
    try {
      return await Texture2D.fromImage(image);
    } finally {
      image.dispose();
    }
  }

  // ---------------------------------------------------------------------
  // Flight
  // ---------------------------------------------------------------------
  vm.Vector3 _pos(double psi) {
    final phi = direction * psi;
    final k = 1.0 + 0.26 * math.sin(2.0 * phi + 0.6) + 0.12 * math.sin(5.0 * phi + 1.7);
    final x = _cx + _a * loopScale * k * math.cos(phi);
    final z = _cz +
        _b * loopScale * (1.0 + 0.22 * math.cos(3.0 * phi + 0.4)) * math.sin(phi);
    final y = altitude + altitudeSwing * math.sin(1.7 * phi + 0.8);
    return vm.Vector3(x, y, z);
  }

  static double _angleDiff(double a, double b) {
    var d = a - b;
    while (d > math.pi) {
      d -= 2.0 * math.pi;
    }
    while (d < -math.pi) {
      d += 2.0 * math.pi;
    }
    return d;
  }

  /// Advances the flight, banks into turns, spins the prop and waves the banner.
  void update(double dt, double elapsedSeconds) {
    final node = root;
    if (node == null) return;

    const eps = 0.002;
    final p0 = _pos(_phi);
    final p1 = _pos(_phi + eps);
    final dx = p1.x - p0.x;
    final dz = p1.z - p0.z;
    final groundPerRad = math.sqrt(dx * dx + dz * dz) / eps;
    if (dt > 0.0 && groundPerRad > 1e-3 && _scriptPos == null) {
      _phi += speed * dt / groundPerRad;
    }

    final a = _pos(_phi);
    final b = _pos(_phi + eps);
    final heading = math.atan2(b.x - a.x, b.z - a.z);
    final ahead = _pos(_phi + 0.02);
    final aheadNext = _pos(_phi + 0.02 + eps);
    final headingAhead = math.atan2(aheadNext.x - ahead.x, aheadNext.z - ahead.z);
    // Turn rate (rad/s): heading change per radian of path * radians per second
    final radPerSec = speed / math.max(groundPerRad, 1.0);
    final yawRate = _angleDiff(headingAhead, heading) / 0.02 * radPerSec;
    final targetRoll = -(yawRate * 4.0).clamp(-0.6, 0.6);
    final slope = (b.y - a.y) / math.max(
      math.sqrt((b.x - a.x) * (b.x - a.x) + (b.z - a.z) * (b.z - a.z)),
      1e-6,
    );
    final targetPitch = math.atan(slope).clamp(-0.4, 0.4);
    final smooth = dt > 0.0 ? math.min(1.0, dt * 2.0) : 1.0;
    final scripted = _scriptPos != null;
    _roll += ((scripted ? 0.0 : targetRoll) - _roll) * smooth;
    _pitch += ((scripted ? 0.0 : targetPitch) - _pitch) * smooth;

    final up = vm.Vector3(0.0, 1.0, 0.0);
    node
      ..position = scripted ? _scriptPos! : a
      ..rotation =
          vm.Quaternion.axisAngle(up, scripted ? _scriptHeading : heading) *
          vm.Quaternion.axisAngle(vm.Vector3(1.0, 0.0, 0.0), -_pitch) *
          vm.Quaternion.axisAngle(vm.Vector3(0.0, 0.0, 1.0), _roll)
      ..scale = vm.Vector3.all(planeScale);

    _propAngle += dt * 70.0;
    _propeller?.rotation = vm.Quaternion.axisAngle(
      vm.Vector3(0.0, 0.0, 1.0),
      _propAngle,
    );

    final geo = _clothGeo;
    if (geo != null) {
      final cloth = BannerPlaneGeometry.buildCloth(elapsedSeconds);
      try {
        geo.applyMeshData(
          MeshData.build(
            positions: cloth.positions,
            normals: cloth.normals,
            texCoords: cloth.uvs,
            indices: _clothIndices ?? cloth.indices,
          ),
        );
      } catch (e) {
        debugPrint('Banner cloth update failed: $e');
      }
    }
  }
}
