import 'package:flutter_scene/scene.dart' as s;
import 'package:vector_math/vector_math.dart' as v;

/// 两盏现场投光灯：左暖右冷，左侧投影。
final class VenueLightingNode extends s.Node {
  VenueLightingNode() : super(name: 'Venue lighting') {
    for (final x in [-5.0, 5.0]) {
      add(
        s.Node(localTransform: v.Matrix4.translationValues(x, 6.7, 3))
          ..addComponent(
            s.SpotLightComponent(
              s.SpotLight(
                color: x < 0 ? v.Vector3(1, .86, .68) : v.Vector3(.65, .83, 1),
                intensity: 38,
                range: 34,
                direction: v.Vector3(-x, -6.7, -7),
                innerConeAngle: .45,
                outerConeAngle: 1.05,
                castsShadow: x < 0,
                shadowSoftness: 2,
                shadowNormalBias: .03,
              ),
            ),
          ),
      );
    }
  }
}
