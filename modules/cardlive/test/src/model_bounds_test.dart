import 'package:cardlive/src/stage/model_bounds.dart';
import 'package:flutter_scene/scene.dart' as scene;
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart' as vm;

void main() {
  test('空光源标记不影响实际网格的包围盒，导入根变换被计入', () {
    final geometry = scene.UnskinnedGeometry()
      ..setLocalBounds(
        vm.Aabb3.minMax(vm.Vector3.all(-0.5), vm.Vector3.all(0.5)),
        null,
      );
    final model =
        scene.Node(localTransform: vm.Matrix4.diagonal3Values(1, 1, -1))
          ..add(scene.Node(name: 'SparkLight.L'))
          ..add(
            scene.Node(
              name: 'body',
              localTransform: vm.Matrix4.translationValues(0, 2, 3),
              mesh: scene.Mesh(geometry, scene.UnlitMaterial()),
            ),
          );
    expect(model.combinedLocalBounds, isNull);
    final bounds = stageModelBounds(model)!;
    expect(bounds.center.x, closeTo(0, 1e-6));
    expect(bounds.center.y, closeTo(2, 1e-6));
    expect(bounds.center.z, closeTo(-3, 1e-6));
  });
}
