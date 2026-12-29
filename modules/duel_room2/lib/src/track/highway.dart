import 'dart:math' as math;
import 'dart:ui';
import 'package:flame_3d/game.dart';
import 'package:flame_3d/resources.dart';
import 'package:flutter/services.dart';

import 'mesh_builder.dart';

/// The distant city is a curved panoramic backdrop. The highway, reflective
/// markers, posts and two nearer rows of buildings are independent geometry.
Future<Mesh> skylineMesh() async {
  final data = await rootBundle.load('packages/duel_room2/assets/skyline.webp');
  final codec = await instantiateImageCodec(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
  );
  final image = (await codec.getNextFrame()).image;
  final texture = await ImageTexture.create(image);
  image.dispose();
  codec.dispose();
  final sky = MeshBuilder();
  Vector3 point(double angle, double y) =>
      Vector3(240 * math.sin(angle), y, -240 * math.cos(angle));
  for (int i = -48; i < 48; i++) {
    final a = i / 48 * math.pi, b = (i + 1) / 48 * math.pi;
    double u(double angle) => (.5 + angle / (math.pi / 2)) % 2;
    double mirrored(double x) => x > 1 ? 2 - x : x;
    final l = mirrored(u(a)), r = mirrored(u(b));
    sky.textured(
      point(a, 113),
      point(b, 113),
      point(b, -23),
      point(a, -23),
      Vector2(l, 0),
      Vector2(r, 0),
      Vector2(r, 1),
      Vector2(l, 1),
    );
  }
  return sky.build(texture: texture);
}

const sectionLength = 48.0;

/// Bake texture variation and lane markings once, never per frame.
Future<Mesh> asphaltMesh() async {
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder);
  final paint = Paint();
  const area = Rect.fromLTWH(0, 0, 768, 2048);
  paint.shader = Gradient.linear(
    Offset.zero,
    const Offset(768, 0),
    const [
      Color(0xff3884b3),
      Color(0xff394567),
      Color(0xff313957),
      Color(0xff524456),
      Color(0xff895863),
      Color(0xff534459),
      Color(0xff303b5a),
      Color(0xff31395a),
      Color(0xff3e86ad),
    ],
    const [0, .056, .15, .42, .50, .58, .72, .94, 1],
  );
  canvas.drawRect(area, paint);
  paint.shader = null;
  final random = math.Random(2);
  for (int i = 0; i < 4800; i++) {
    final x = random.nextDouble() * 768;
    final y = random.nextDouble() * 2048;
    paint.color = i.isEven ? const Color(0x0ffff0ca) : const Color(0x18071635);
    canvas.drawRect(
      Rect.fromLTWH(
        x,
        y,
        random.nextDouble() * 2 + 1,
        random.nextDouble() * 140,
      ),
      paint,
    );
  }
  for (final x in [16.0, 745.0]) {
    paint.color = const Color(0xffffba68);
    canvas.drawRect(Rect.fromLTWH(x, 0, 7, 2048), paint);
  }
  paint.color = const Color(0xffd5def6);
  for (final x in [200.0, 384.0, 568.0]) {
    for (int i = 0; i < 6; i++) {
      canvas.drawRect(Rect.fromLTWH(x - 3, 2048 * i / 6 + 6, 6, 129), paint);
    }
  }
  final picture = recorder.endRecording();
  final image = await picture.toImage(768, 2048);
  final texture = await ImageTexture.create(image);
  image.dispose();
  picture.dispose();
  final m = MeshBuilder();
  m.textured(
    Vector3(-7, 0, -sectionLength),
    Vector3(7, 0, -sectionLength),
    Vector3(7, 0, 0),
    Vector3(-7, 0, 0),
    Vector2(0, 0),
    Vector2(1, 0),
    Vector2(1, 1),
    Vector2(0, 1),
  );
  return m.build(texture: texture);
}

Mesh roadsideMesh() {
  final m = MeshBuilder();
  for (final s in [-1.0, 1.0]) {
    m.box(7 * s, .41, -24, .22, .88, 48, 0x203054);
    m.box(7 * s, .865, -24, .31, .085, 48, 0x6cfcff);
    m.box(6.88 * s, .17, -24, .042, .035, 48, 0x4cd4fc);
    for (var i = 0; i < 16; i++) {
      final z = -i * 3.0 - 1.5;
      m.box(6.88 * s, .47, z, .044, .36, 2.55, 0x344976);
      m.box(6.84 * s, .48, z, .06, .11, 2.17, i % 4 == 0 ? 0xff9661 : 0x66f2fb);
    }
    for (final z in [-8.0, -32.0]) {
      m.box(7.34 * s, 3.14, z, .16, 6.3, .19, 0x293552);
      m.box(7.32 * s, 3.32, z + .11, .071, 5.5, .022, 0xfdae85);
      m.box(6.06 * s, 6.2, z, 2.7, .15, .23, 0x273551);
      m.box(5.56 * s, 6.112, z, 1.65, .062, .195, 0xffefb3);
    }
    for (int i = 0; i < 3; i++) {
      final x = s * (27 + 9 * (i % 2));
      final z = -5.0 - i * 16;
      final h = 5.0 + ((i + (s > 0 ? 1 : 0)) % 3) * 4;
      m.box(x, h / 2 - 8, z, 5, h + 16, 6, [0x3a4168, 0x573e62, 0x38355e][i]);
      m.box(x, h, z, 5.2, .2, 6.3, 0xc78390);
      m.box(x - 2.4 * s, h / 2 - 2, z + 3.04, .045, h + 4, .04, 0xffb499);
      m.box(x + 1.8 * s, h / 2 - 1, z + 3.04, .095, h + 2, .04, 0x7983ae);
      if (i == 0) {
        m.box(x, h + .52, z, 3.1, 1, 3, 0x545278);
        m.box(x, h + 1.8, z, .088, 2, .088, 0x977292);
        m.box(x, h + 2.9, z, .15, .18, .15, 0xff9061);
      }
      for (int j = 1; j < 13; j++) {
        final col = (j + i) % 4 == 0
            ? (i == 2 ? 0x79dcfe : 0xffb795)
            : 0x626da0;
        m.box(x - 2.52 * s, h - j * 1.0, z, .05, .13, 5.2, col);
        m.box(x, h - j * 1.0, z + 3.02, 4.4, .13, .05, col);
      }
    }
  }
  return m.build();
}

Mesh contactShadow() {
  final m = MeshBuilder();
  Vector3 edge(int i) => Vector3(
    .61 * math.sin(i * math.pi / 12),
    .009,
    1.48 * math.cos(i * math.pi / 12),
  );
  final center = Vector3(0, .009, 0);
  for (int i = 0; i < 24; i++) {
    m.face(center, edge(i), edge(i + 1), center, 0x1b1e38);
  }
  return m.build();
}
