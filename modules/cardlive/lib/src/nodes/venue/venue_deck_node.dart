import 'package:flutter_scene/scene.dart' as s;
import 'package:vector_math/vector_math.dart' as v;

import '../../stage/stage_venue_layout.dart';
import 'venue_primitives.dart';

/// 舞台台面、阶梯、地砖、台口金属嵌边与评委区地毯。
final class VenueDeckNode extends s.Node {
  VenueDeckNode(VenuePalette palette) : super(name: 'Venue deck') {
    add(
      boxNode(
        v.Vector3(StageVenueLayout.stageWidth, .36, _depth),
        palette.ink,
        v.Vector3(0, -.23, _center),
      ),
    );
    // 哑光石墨地砖：低对比接缝保留比例，不用亮灰平面抢模型的光。
    final tiles = [
      flatMaterial(.022, .032, .045),
      flatMaterial(.018, .027, .039),
    ];
    for (var x = 0; x < 6; x++) {
      for (var z = 0; z < 6; z++) {
        add(
          boxNode(
            v.Vector3(_width / 6 - .025, .04, _depth / 6 - .025),
            tiles[(x + z) % 2],
            v.Vector3(
              -_width / 2 + (x + .5) * _width / 6,
              -.045,
              _rear + (z + .5) * _depth / 6,
            ),
          ),
        );
      }
    }
    for (final y in [-.12, -.34]) {
      add(
        boxNode(
          v.Vector3(_width + .05, .025, .035),
          palette.warm,
          v.Vector3(0, y, _front + .025),
        ),
      );
      for (final side in [-1.0, 1.0]) {
        add(
          boxNode(
            v.Vector3(.035, .025, _depth),
            palette.gold,
            v.Vector3(side * (_width / 2 + .025), y, _center),
          ),
        );
      }
    }
    // 台面细金属嵌边，台口留出表演者活动范围。
    add(
      boxNode(
        v.Vector3(_width - .7, .012, .025),
        palette.gold,
        v.Vector3(0, -.017, _front - .35),
      ),
    );
    for (final side in [-1.0, 1.0]) {
      add(
        boxNode(
          v.Vector3(.025, .012, _depth - .7),
          palette.gold,
          v.Vector3(side * (_width / 2 - .35), -.017, _center),
        ),
      );
      for (var step = 0; step < 3; step++) {
        final at = v.Vector3(
          side * 9.0,
          -.43 - step * .16,
          _front + .35 + step * .65,
        );
        add(
          boxNode(v.Vector3(2.2, .16, .65), flatMaterial(.018, .027, .036), at),
        );
        add(
          boxNode(
            v.Vector3(2.15, .02, .025),
            palette.warm,
            at + v.Vector3(0, .085, .28),
          ),
        );
      }
    }
    final carpet = flatMaterial(.018, .015, .022);
    add(
      boxNode(
        v.Vector3(15.5, .05, 3.7),
        carpet,
        v.Vector3(0, -.94, StageVenueLayout.judgeZ),
      ),
    );
    for (final z in [
      StageVenueLayout.judgeZ - 1.8,
      StageVenueLayout.judgeZ + 1.8,
    ]) {
      add(
        boxNode(
          v.Vector3(15.4, .014, .025),
          palette.gold,
          v.Vector3(0, -.906, z),
        ),
      );
    }
    for (var i = 0; i < 11; i++) {
      add(
        boxNode(
          v.Vector3(.22, .018, .07),
          palette.warm,
          v.Vector3((i - 5) * 1.65, -.89, StageVenueLayout.judgeZ + 2.5),
        ),
      );
    }
  }

  static const _width = StageVenueLayout.stageWidth;
  static const _front = StageVenueLayout.stageFrontZ;
  static const _rear = StageVenueLayout.backWallZ;
  static const _depth = _front - _rear;
  static const _center = (_front + _rear) / 2;
}
