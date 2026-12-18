/// 洗牌 / 卡组顶脉冲的时长断言（设计稿 `03 动效时间轴` 第 09 行）。
///
/// 09 行给了三条独立时间轴：手牌扇形重排 **320ms**（见
/// `hand_fan_layout_test.dart`）、卡组顶 **280ms**、切洗时卡堆抖动 **280ms**。
/// 这里把后两条的时长与"抖完必须回正"钉死。
library;

import 'package:duel_room3/field/vfx/vfx_runtime.dart';
import 'package:duel_room3/field/components/pile/pile_component.dart';
import 'package:duel_room3/field/models/field_layout.dart';
import 'package:flame_3d/camera.dart';
import 'package:flame_3d/components.dart';
import 'package:flame_3d/resources.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart';

/// 取当前挂在管理器下的第一块卡面（临时效果都在这里）。
MeshComponent onlyPlate(VfxRuntime runtime) => runtime.children
    .whereType<MeshComponent>()
    .firstWhere((c) => c.mesh is PlaneMesh);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('卡组洗牌：上下两摞分开再交叉换位，630ms 后卸载', () async {
    final runtime = VfxRuntime.instance;
    runtime.configure(CameraComponent3D());
    await runtime.onLoad();
    final deckSlot = Field3DLayout.buildSlots(
      0,
    ).firstWhere((slot) => slot.label == 'self_deck');
    final pile = PileComponent(slot: deckSlot, myController: 0);
    pile.applyState(count: 6);
    final at = deckSlot.center;
    await pile.playShuffle();

    // 6 张临时卡背：一摞牌，每张沿 +Y 错开 6mm。
    final plates = runtime.children
        .whereType<MeshComponent>()
        .where((c) => c.mesh is PlaneMesh)
        .toList();
    expect(plates, hasLength(6));
    final starts = [
      for (var i = 0; i < plates.length; i++)
        at + Vector3(0, 0.045 + 0.006 * i, 0),
    ];

    // 110ms ≈ split 阶段中段（220ms 的一半）：上下两摞沿 Z 分开、方向相反。
    runtime.update(0.11);
    for (var i = 0; i < plates.length; i++) {
      final dz = plates[i].position.z - starts[i].z;
      expect(
        dz.sign,
        i.isEven ? -1.0 : 1.0,
        reason: '偶数张（上摞）向 -Z 分开，奇数张（下摞）向 +Z',
      );
      expect(dz.abs(), greaterThan(0.01));
    }

    // 走完 550ms：两摞已经交叉到对面（上下互换），且抬升回落到牌堆高度。
    runtime.update(0.44);
    for (var i = 0; i < plates.length; i++) {
      final dz = plates[i].position.z - starts[i].z;
      expect(dz.sign, i.isEven ? 1.0 : -1.0, reason: '交叉完成：上摞落到 +Z、下摞换到 -Z');
      expect(plates[i].position.y, closeTo(starts[i].y, 1e-3));
    }

    // ttl 0.63 → 到点摘牌。
    runtime.update(0.09);
    expect(
      runtime.children.whereType<MeshComponent>().where(
        (c) => c.mesh is PlaneMesh,
      ),
      isEmpty,
    );
  });

  test('卡组顶脉冲 280ms：压顶后回到牌堆高度并卸载', () async {
    final runtime = VfxRuntime.instance;
    runtime.configure(CameraComponent3D());
    await runtime.onLoad();
    final deckSlot = Field3DLayout.buildSlots(
      0,
    ).firstWhere((slot) => slot.label == 'self_deck');
    final pile = PileComponent(slot: deckSlot, myController: 0);
    final at = deckSlot.center;
    pile.playDeckTopPulse();
    final plate = onlyPlate(runtime);
    final start = plate.position.clone();

    runtime.update(0.14);
    // 压顶：高度单调下降（0.06 → 0.032，压在牌堆顶那张卡面上）
    expect(plate.position.y, lessThan(start.y));

    runtime.update(0.15);
    expect(plate.position.y, closeTo(at.y + 0.032, 1e-5));

    runtime.update(0.02);
    expect(
      runtime.children.whereType<MeshComponent>().where(
        (c) => c.mesh is PlaneMesh,
      ),
      isEmpty,
    );
  });

  test('洗牌张数跟随牌堆实际张数且不设上限', () async {
    final runtime = VfxRuntime.instance;
    runtime.configure(CameraComponent3D());
    await runtime.onLoad();
    final deckSlot = Field3DLayout.buildSlots(
      0,
    ).firstWhere((slot) => slot.label == 'self_deck');
    final pile = PileComponent(slot: deckSlot, myController: 0);
    pile.applyState(count: 8);
    await pile.playShuffle();
    final plates = runtime.children
        .whereType<MeshComponent>()
        .where((c) => c.mesh is PlaneMesh)
        .toList();
    expect(plates, hasLength(8));
  });
}
