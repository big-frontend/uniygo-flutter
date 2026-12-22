import 'dart:math' as math;

import 'package:flutter_scene/scene.dart' as s;
import 'package:vector_math/vector_math.dart' as v;

import '../../stage/stage_venue_layout.dart';
import 'venue_primitives.dart';

/// 舞台背景：门框、LED 墙像素条与钻石徽记。
final class VenueBackdropNode extends s.Node {
  VenueBackdropNode(VenuePalette palette)
    : super(
        name: 'Proscenium and LED wall',
        localTransform: v.Matrix4.translationValues(
          0,
          0,
          StageVenueLayout.backWallZ,
        ),
      ) {
    final graphite = flatMaterial(.012, .019, .032);
    add(
      boxNode(v.Vector3(20.5, 7.4, .7), palette.ink, v.Vector3(0, 3.5, -.25)),
    );
    // 三重门框像演播厅的实体舞美，窄灯带留出暗部层次。
    for (var layer = 0; layer < 3; layer++) {
      final halfWidth = 9.0 + layer * .48;
      final top = 6.65 + layer * .32;
      final z = .12 - layer * .18;
      final trim = layer == 1 ? palette.warm : palette.gold;
      add(
        boxNode(
          v.Vector3(halfWidth * 2, .055, .09),
          trim,
          v.Vector3(0, top, z),
        ),
      );
      for (final side in [-1.0, 1.0]) {
        add(
          boxNode(
            v.Vector3(.055, top - .25, .09),
            trim,
            v.Vector3(side * halfWidth, (top + .25) / 2, z),
          ),
        );
      }
    }
    add(boxNode(v.Vector3(17.5, 5.6, .18), graphite, v.Vector3(0, 3.35, .2)));
    for (var i = 0; i < 43; i++) {
      final pixel = flatMaterial(.015, .06, .09);
      _pixels.add(pixel);
      add(
        boxNode(
          v.Vector3(.376, 5.28, .04),
          pixel,
          v.Vector3((i - 21) * .4, 3.35, .32),
        ),
      );
    }
    // 屏幕的分层地平线和中央钻石标记，呼应卡牌世界的几何语言。
    for (final y in [.85, 5.85]) {
      add(
        boxNode(v.Vector3(16.6, .018, .025), palette.ice, v.Vector3(0, y, .37)),
      );
    }
    final emblem = s.Node(
      localTransform: v.Matrix4.translationValues(0, 3.45, .41),
    );
    for (final radius in [.66, 1.0]) {
      final vertices = [
        v.Vector3(0, radius, 0),
        v.Vector3(radius * .72, 0, 0),
        v.Vector3(0, -radius, 0),
        v.Vector3(-radius * .72, 0, 0),
      ];
      for (var i = 0; i < 4; i++) {
        emblem.add(
          rodNode(vertices[i], vertices[(i + 1) % 4], .024, palette.warm),
        );
      }
    }
    add(emblem);
    for (final side in [-1.0, 1.0]) {
      final wing = s.Node(
        localTransform: v.Matrix4.translationValues(side * 10.6, 0, 1.0)
          ..rotateY(-side * .24),
      );
      wing.add(
        boxNode(v.Vector3(1.55, 6.5, .32), graphite, v.Vector3(0, 3.3, 0)),
      );
      for (var strip = 0; strip < 5; strip++) {
        wing.add(
          boxNode(
            v.Vector3(.06, 5.8, .04),
            strip.isEven ? palette.ice : palette.gold,
            v.Vector3((strip - 2) * .25, 3.3, .2),
          ),
        );
      }
      add(wing);
    }
  }

  final _pixels = <s.UnlitMaterial>[];

  void tick(double time) {
    for (var i = 0; i < _pixels.length; i++) {
      final wave = .5 + .5 * math.sin(time * .35 + i * .18);
      final crest = math
          .pow(.5 + .5 * math.sin(time * .22 - i * .11), 5)
          .toDouble();
      _pixels[i].baseColorFactor = v.Vector4(
        .012 + crest * .16,
        .035 + wave * .08 + crest * .04,
        .08 + wave * .14,
        1,
      );
    }
  }
}
