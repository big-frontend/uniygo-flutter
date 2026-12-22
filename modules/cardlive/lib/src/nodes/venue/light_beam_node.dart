import 'dart:math' as math;

import 'package:flutter_scene/scene.dart' as s;
import 'package:vector_math/vector_math.dart' as v;

import 'venue_primitives.dart';

/// 从吊环灯位射向场内的锥形光束。
final class LightBeamNode extends s.Node {
  LightBeamNode({required this.source, required this.phase, required bool warm})
    : super(name: 'Light beam') {
    final material =
        flatMaterial(warm ? .85 : .18, warm ? .61 : .51, warm ? .28 : .85)
          ..alphaMode = s.AlphaMode.blend
          ..baseColorFactor.w = .014;
    mesh = s.Mesh(
      s.CylinderGeometry(
        bottomRadius: .8,
        topRadius: .05,
        height: 1,
        radialSegments: 16,
        topCap: false,
        bottomCap: false,
      ),
      material,
    );
    castsShadows = false;
  }

  final v.Vector3 source;
  final double phase;

  void tick(double time) {
    final target = v.Vector3(
      math.sin(time * .19 + phase) * 8,
      0,
      -6 + math.cos(time * .17 + phase) * 7,
    );
    final direction = source - target;
    localTransform = v.Matrix4.compose(
      (source + target) * .5,
      v.Quaternion.fromTwoVectors(v.Vector3(0, 1, 0), direction.normalized()),
      v.Vector3(1, direction.length, 1),
    );
  }
}
