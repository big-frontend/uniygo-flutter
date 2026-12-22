import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart'
    show
        Color,
        FontWeight,
        Offset,
        TextDirection,
        TextPainter,
        TextSpan,
        TextStyle;
import 'package:flutter_scene/scene.dart' as s;
import 'package:vector_math/vector_math.dart' as v;

import '../venue/venue_primitives.dart';

/// 单个评委席：椅子、控制台、人物模型与背后名牌。
final class JudgeStationNode extends s.Node {
  JudgeStationNode._(this._index, this._button, String name, v.Vector3 at)
    : super(name: name, localTransform: v.Matrix4.translation(at));

  static Future<JudgeStationNode> create({
    required int index,
    required String name,
    required String asset,
    required v.Vector3 at,
    required v.Vector3 accent,
  }) async {
    final button = flatMaterial(.5, .015, .025);
    final station = JudgeStationNode._(index, button, name, at);
    station._buildFurniture(accent);
    final person = await s.Node.fromGlbAsset(
      'packages/resource_model/assets/judges/$asset.glb',
    );
    station.add(person);
    await station._addNameplate();
    return station;
  }

  final int _index;
  final s.UnlitMaterial _button;

  void _buildFurniture(v.Vector3 accent) {
    final leather = litMaterial(.018, .02, .03);
    final trim = flatMaterial(accent.x * .7, accent.y * .7, accent.z * .7);
    // 矮椅背不遮住人物肩背；扶手与控制台都在面向舞台的一侧。
    final furniture = s.Node(
      name: 'Chair facing the stage',
      localTransform: v.Matrix4.rotationY(math.pi),
    );
    furniture.add(
      boxNode(v.Vector3(1.1, .55, .20), leather, v.Vector3(0, .90, -.43)),
    );
    furniture.add(
      boxNode(v.Vector3(1.12, .18, .95), leather, v.Vector3(0, .63, 0)),
    );
    furniture.add(
      boxNode(v.Vector3(1.12, .05, .05), trim, v.Vector3(0, 1.19, -.34)),
    );
    for (final x in [-.60, .60]) {
      furniture.add(
        boxNode(v.Vector3(.12, .15, 1.0), trim, v.Vector3(x, .96, 0)),
      );
    }
    furniture.add(
      boxNode(v.Vector3(1.40, 1.06, .50), leather, v.Vector3(0, .55, .90)),
    );
    furniture.add(
      s.Node(
        mesh: s.Mesh(
          s.CylinderGeometry(bottomRadius: .16, topRadius: .16, height: .07),
          _button,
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
    add(furniture);
  }

  Future<void> _addNameplate() async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder)
      ..drawColor(const Color(0xFF101522), ui.BlendMode.src);
    final painter = TextPainter(
      text: TextSpan(
        text: '${['DM', 'GX', "5D’S", 'ZEXAL'][_index]}  $name',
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
    add(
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
  }

  void applyReaction(double reaction) {
    _button.baseColorFactor = v.Vector4(
      .5 + reaction * 1.5,
      .015 + reaction * .3,
      .025,
      1,
    );
  }
}
