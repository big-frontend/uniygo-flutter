import 'package:flutter_scene/scene.dart' as s;
import 'package:vector_math/vector_math.dart' as v;

import 'venue_primitives.dart';

/// 场馆外壳：吸音墙、侧墙肋板与环形洗墙灯带。
final class VenueArchitectureNode extends s.Node {
  VenueArchitectureNode(VenuePalette palette)
    : super(name: 'Venue architecture') {
    add(boxNode(v.Vector3(80, .2, 80), palette.ink, v.Vector3(0, -1.06, 0)));
    final wall = flatMaterial(.009, .015, .025);
    final panel = flatMaterial(.017, .026, .039);
    add(boxNode(v.Vector3(45, 12, .45), wall, v.Vector3(0, 4.9, -23)));
    _audienceWall.localTransform = v.Matrix4.translationValues(
      0,
      0,
      _audienceZ,
    );
    _audienceWall.add(
      boxNode(v.Vector3(45, 12, .4), wall, v.Vector3(0, 4.9, 0)),
    );
    for (var i = -5; i <= 5; i++) {
      final x = i * 4.0;
      _audienceWall.add(
        boxNode(v.Vector3(3.8, 8, .2), panel, v.Vector3(x, 4, -.28)),
      );
      _audienceWall.add(
        boxNode(v.Vector3(2.1, .05, .04), palette.ice, v.Vector3(x, 1, -.4)),
      );
      _audienceWall.add(
        boxNode(
          v.Vector3(.04, 5.6, .04),
          palette.gold,
          v.Vector3(x + 1.8, 4.5, -.4),
        ),
      );
    }
    _audienceWall.add(
      boxNode(v.Vector3(44, .12, .15), palette.gold, v.Vector3(0, 8.8, -.24)),
    );
    add(_audienceWall);
    for (final side in [-1.0, 1.0]) {
      add(boxNode(v.Vector3(.4, 11, 39), wall, v.Vector3(side * 22, 4.4, -4)));
      for (var bay = 0; bay < 9; bay++) {
        final z = -20.0 + bay * 4.2;
        final rib = boxNode(
          v.Vector3(.30, 7.8, 2.9),
          panel,
          v.Vector3(side * 21.6, 3.4, z),
        );
        rib.localTransform.rotateY(side * .12);
        add(rib);
        add(
          boxNode(
            v.Vector3(.08, 6.3, .045),
            palette.gold,
            v.Vector3(side * 21.35, 3.4, z - 1.35),
          ),
        );
        add(
          boxNode(
            v.Vector3(.1, .035, 2.2),
            palette.ice,
            v.Vector3(side * 21.3, .25, z),
          ),
        );
      }
      add(
        boxNode(
          v.Vector3(.16, .15, 38),
          palette.gold,
          v.Vector3(side * 21.1, 8.8, -4),
        ),
      );
    }
  }

  static const _audienceZ = 15.45;
  final s.Node _audienceWall = s.Node(name: 'Rear of auditorium');

  // 环场反拍需要裁判席背墙。全景机位退到场外时让出视线。
  void updateSightline(v.Vector3 eye) {
    _audienceWall.visible = eye.z < _audienceZ - .55;
  }
}
