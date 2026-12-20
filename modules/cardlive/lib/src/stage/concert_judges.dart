import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart'
    show
        TextPainter,
        TextSpan,
        TextStyle,
        FontWeight,
        TextDirection,
        Color,
        Offset;
import 'package:flutter_scene/scene.dart' as s;
import 'package:vector_math/vector_math.dart' as v;
import 'stage_venue_layout.dart';

const concertJudgeNames = ['武藤游戏', '游城十代', '不动游星', '九十九游马'];
const concertJudgeAssets = [
  'yugi_muto',
  'jaden_yuki',
  'yusei_fudo',
  'yuma_tsukumo',
];

/// 台下评委面向 -Z 舞台，镜头从后方看到独立 Blender 角色的发型和穿搭。
class ConcertJudges {
  final root = s.Node(name: 'Offstage judges');
  final _buttons = <s.UnlitMaterial>[];
  double _reaction = 0;
  static Future<ConcertJudges> create() async {
    final judges = ConcertJudges();
    for (var i = 0; i < 4; i++) {
      final accent = [
        v.Vector3(.65, .32, 1),
        v.Vector3(1, .12, .08),
        v.Vector3(.05, .45, 1),
        v.Vector3(1, .24, .08),
      ][i];
      final at = v.Vector3((1.5 - i) * 3.1, -0.92, StageVenueLayout.judgeZ);
      final frame = s.Node(
        name: concertJudgeNames[i],
        localTransform: v.Matrix4.translation(at),
      );
      final furniture = s.Node(
        name: 'Chair facing the stage',
        localTransform: v.Matrix4.rotationY(math.pi),
      );
      final leather = judges._lit(v.Vector3(.018, .02, .03));
      final trim = judges._flat(accent * .7);
      // 矮椅背不遮住人物肩背；扶手与控制台都在面向舞台的一侧。
      furniture.add(
        judges._box(v.Vector3(1.1, .55, .20), leather, v.Vector3(0, .90, -.43)),
      );
      furniture.add(
        judges._box(v.Vector3(1.12, .18, .95), leather, v.Vector3(0, .63, 0)),
      );
      furniture.add(
        judges._box(v.Vector3(1.12, .05, .05), trim, v.Vector3(0, 1.19, -.34)),
      );
      for (final x in [-.60, .60]) {
        furniture.add(
          judges._box(v.Vector3(.12, .15, 1.0), trim, v.Vector3(x, .96, 0)),
        );
      }
      furniture.add(
        judges._box(
          v.Vector3(1.40, 1.06, .50),
          leather,
          v.Vector3(0, .55, .90),
        ),
      );
      final button = judges._flat(v.Vector3(.5, .015, .025));
      judges._buttons.add(button);
      furniture.add(
        s.Node(
          mesh: s.Mesh(
            s.CylinderGeometry(bottomRadius: .16, topRadius: .16, height: .07),
            button,
          ),
          localTransform: v.Matrix4.translationValues(0, 1.12, .9),
        ),
      );
      furniture.add(
        s.Node(
          mesh: s.Mesh(
            s.CylinderGeometry(bottomRadius: .23, topRadius: .20, height: .54),
            leather,
          ),
          localTransform: v.Matrix4.translationValues(0, .28, 0),
        ),
      );
      furniture.add(
        s.Node(
          mesh: s.Mesh(
            s.CylinderGeometry(bottomRadius: .60, topRadius: .55, height: .07),
            leather,
          ),
          localTransform: v.Matrix4.translationValues(0, .04, 0),
        ),
      );
      frame.add(furniture);
      // GLB 导入时 Scene 翻转 Z：资产的 +Z 正面变为 -Z，正好面向舞台。
      final person = await s.Node.fromGlbAsset(
        'packages/resource_model/assets/judges/${concertJudgeAssets[i]}.glb',
      );
      frame.add(person);
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder)
        ..drawColor(const Color(0xFF101522), ui.BlendMode.src);
      final painter = TextPainter(
        text: TextSpan(
          text: '${['DM', 'GX', "5D’S", 'ZEXAL'][i]}  ${concertJudgeNames[i]}',
          style: const TextStyle(
            color: Color(0xFFFFE0A0),
            fontSize: 29,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 480);
      canvas.translate(480, 0);
      canvas.scale(-1, 1);
      painter.paint(
        canvas,
        Offset((480 - painter.width) / 2, (88 - painter.height) / 2),
      );
      final picture = recorder.endRecording();
      final image = await picture.toImage(480, 88);
      final texture = await s.Texture2D.fromImage(image);
      image.dispose();
      picture.dispose();
      frame.add(
        s.Node(
          name: 'Rear-facing nameplate',
          mesh: s.Mesh(
            s.PlaneGeometry(width: 1.25, depth: .23),
            s.UnlitMaterial(colorTexture: texture)..doubleSided = true,
          ),
          localTransform: v.Matrix4.translationValues(0, .92, .56)
            ..rotateX(math.pi / 2),
        ),
      );
      judges.root.add(frame);
    }
    return judges;
  }

  s.Material _lit(v.Vector3 c) => s.PhysicallyBasedMaterial()
    ..baseColorFactor = v.Vector4(c.x, c.y, c.z, 1)
    ..metallicFactor = .1
    ..roughnessFactor = .5;
  s.UnlitMaterial _flat(v.Vector3 c) =>
      s.UnlitMaterial()..baseColorFactor = v.Vector4(c.x, c.y, c.z, 1);
  s.Node _box(v.Vector3 size, s.Material m, v.Vector3 at) => s.Node(
    mesh: s.Mesh(s.CuboidGeometry(size), m),
    localTransform: v.Matrix4.translation(at),
  );
  void react() {
    _reaction = 1;
  }

  void tick(double dt) {
    _reaction = math.max(0, _reaction - dt * .6);
    for (final button in _buttons) {
      button.baseColorFactor = v.Vector4(
        .5 + _reaction * 1.5,
        .015 + _reaction * .3,
        .025,
        1,
      );
    }
  }
}
