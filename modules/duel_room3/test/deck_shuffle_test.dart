/// 洗牌 / 卡组顶脉冲的时长断言（设计稿 `03 动效时间轴` 第 09 行）。
///
/// 09 行给了三条独立时间轴：手牌扇形重排 **320ms**（见
/// `hand_fan_layout_test.dart`）、卡组顶 **280ms**、切洗时卡堆抖动 **280ms**。
/// 这里把后两条的时长与"抖完必须回正"钉死。
library;

import 'package:duel_room3/field/fx/effects_manager.dart';
import 'package:flame_3d/camera.dart';
import 'package:flame_3d/components.dart';
import 'package:flame_3d/resources.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart';

/// 取当前挂在管理器下的第一块卡面（临时效果都在这里）。
MeshComponent onlyPlate(EffectsManager fx) => fx.children
    .whereType<MeshComponent>()
    .firstWhere((c) => c.mesh is PlaneMesh);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('卡堆抖动 280ms：中途偏出、抖完回正、300ms 后卸载', () async {
    final fx = EffectsManager(camera: CameraComponent3D());
    await fx.onLoad();
    final at = Vector3(1, 0, 2);
    await fx.playDeckShuffle(at);
    final plate = onlyPlate(fx);
    final base = plate.position.clone();

    // 半程（140ms）：阻尼正弦此时偏到一侧，且整体还在轻微放大
    fx.update(0.14);
    expect(plate.position.x - base.x, isNot(closeTo(0, 0.005)));
    expect((plate.position.x - base.x).abs(), lessThan(0.08));

    // 走完 280ms：回到牌堆位置、缩放回 1
    fx.update(0.15);
    expect(plate.position.x, closeTo(base.x, 1e-5));
    expect(plate.scale.x, closeTo(1.0, 0.06));

    // ttl 0.30 → 到点摘牌
    fx.update(0.05);
    expect(
      fx.children.whereType<MeshComponent>().where((c) => c.mesh is PlaneMesh),
      isEmpty,
    );
  });

  test('卡组顶脉冲 280ms：压顶后回到牌堆高度并卸载', () async {
    final fx = EffectsManager(camera: CameraComponent3D());
    await fx.onLoad();
    final at = Vector3(1, 0, 2);
    fx.playDeckTopPulse(at);
    final plate = onlyPlate(fx);
    final start = plate.position.clone();

    fx.update(0.14);
    // 压顶：高度单调下降（0.06 → 0.032，压在牌堆顶那张卡面上）
    expect(plate.position.y, lessThan(start.y));

    fx.update(0.15);
    expect(plate.position.y, closeTo(at.y + 0.032, 1e-5));

    fx.update(0.02);
    expect(
      fx.children.whereType<MeshComponent>().where((c) => c.mesh is PlaneMesh),
      isEmpty,
    );
  });
}
