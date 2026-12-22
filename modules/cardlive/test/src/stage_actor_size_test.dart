// 底座几何需要 GPU；在浏览器中验证与 Web 舞台相同的 WebGL 路径。
@TestOn('browser')
library;

import 'dart:math' as math;
import 'dart:ui';

import 'package:cardlive/src/monster_catalog.dart';
import 'package:cardlive/src/nodes/stage_actor_node.dart';
import 'package:cardlive/src/stage/stage_controller.dart';
import 'package:cardlive/src/util/model_bounds.dart';
import 'package:flutter_scene/scene.dart' as scene;
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart' as vm;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const monster = LiveMonster(
    id: 'test',
    name: 'test',
    code: 1,
    description: '',
    accent: Color(0xffffffff),
  );

  for (final sourceScale in [.03, 1.0, 100.0]) {
    test('原始尺寸 $sourceScale 的模型在待机和召唤位移后保持舞台尺寸', () {
      final geometry = scene.UnskinnedGeometry()
        ..setLocalBounds(
          vm.Aabb3.minMax(vm.Vector3(-1, -2, -1), vm.Vector3(1, 3, 1)),
          null,
        );
      final template =
          scene.Node(
            localTransform: vm.Matrix4.diagonal3Values(
              sourceScale,
              sourceScale,
              -sourceScale,
            ),
          )..add(
            scene.Node(
              mesh: scene.Mesh(geometry, scene.UnlitMaterial()),
              localTransform: vm.Matrix4.translationValues(3, 4, 5),
            ),
          );
      final controller = StageController();
      addTearDown(controller.dispose);
      final actor = StageActorNode.fromTemplate(
        controller.add(monster),
        template,
      );
      actor.localTransform = vm.Matrix4.identity();
      for (final position in [
        vm.Vector3.zero(),
        vm.Vector3(4, 2, -8),
        vm.Vector3.zero(),
      ]) {
        actor.setMotionPose(vm.Matrix4.translation(position)..rotateY(math.pi));
        final bounds = stageModelBounds(actor.model)!;
        final dimensions = bounds.max - bounds.min;
        expect(dimensions.y, closeTo(2.5, 1e-5));
        expect(bounds.min.y, closeTo(position.y, 1e-5));
        expect(bounds.center.x, closeTo(position.x, 1e-5));
        expect(bounds.center.z, closeTo(position.z, 1e-5));
      }
      // 模板可供后续怪兽复用，不受实例姿态影响。
      expect(template.localTransform.entry(0, 0), closeTo(sourceScale, 1e-6));
      actor.setBaseVisible(false);
      expect(actor.model.parent!.parent!.visible, isTrue);
      expect(actor.children.skip(1).every((child) => !child.visible), isTrue);
    });
  }
}
