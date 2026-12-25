/// 3D 手牌扇形的悬停「让位」与点击按压反馈。
///
/// 两条交互都只改卡的**目标位姿 / 目标尺寸**：悬停走 `_from`/`_to` 补间，
/// 按压是每帧推进的一小段缩放；卡上的状态（可选中描边、红点、连锁角标）
/// 一律不碰。这里直接 new 组件、手动喂 dt（不挂 FlameGame），断言的是组件
/// 层算出来的位姿与可读状态，不是渲染结果。
library;

import 'package:duel_room3/field/components/hand_fan/hand_fan_component.dart';
import 'package:duel_room3/field/util/raycast_3d.dart';
import 'package:duel_room3/field/models/field_layout.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart';
import 'package:biz/duel/states/duel_chain_state.dart';

void main() {
  /// 手牌换算，与 `duel_scene_mixin` 里的 `handWpp` 一致。
  const wpp = Field3DLayout.handUnit;

  /// 平铺（与场景里一致）：深度错层只是几毫米的抬升、没有透视补偿，
  /// 所以位姿差可以直接按世界单位断言。
  HandFanComponent fanOf([List<int>? codes]) {
    final fan = HandFanComponent(
      codes: const [],
      worldPerDesignPx: wpp,
      selfSide: true,
      layFlat: true,
    );
    fan.setCodes(codes ?? const [1000, 1001, 1002]);
    return fan;
  }

  /// 手动推进动画：组件没挂 game，测试自己每帧喂 dt。
  void advance(HandFanComponent fan, [double seconds = 0.5]) {
    const step = 0.02;
    final rounds = (seconds / step).ceil();
    for (var i = 0; i < rounds; i++) {
      fan.update(step);
    }
  }

  /// 从正前方（+Z）垂直打向某张卡心的射线，水平偏移 [dx] 世界单位。
  Ray3D probe(HandFanComponent fan, int index, double dx) => Ray3D(
    origin: fan.cardCenter(index)! + Vector3(dx, 0, 0.5),
    direction: Vector3(0, 0, -1),
  );

  group('按压反馈 press', () {
    test('按下进入按压态，时长走完自动清空', () {
      final fan = fanOf();
      expect(fan.pressedSequences, isEmpty);

      fan.press(1);
      expect(fan.pressedSequences, {1});

      // 才过 50ms（总时长 110ms）：还在按着。
      advance(fan, 0.05);
      expect(fan.pressedSequences, {1});
      expect(fan.pressProgress(1), greaterThan(0));

      // 走完：自动出表，卡面回到原尺寸，不留残影。
      advance(fan, 0.2);
      expect(fan.pressedSequences, isEmpty);
      expect(fan.pressProgress(1), 0);
    });

    test('重复调用幂等：按压没播完时再点同一张不重启动画', () {
      final fan = fanOf();
      fan.press(0);
      advance(fan, 0.04);
      final progress = fan.pressProgress(0);
      expect(progress, greaterThan(0));

      fan.press(0);
      fan.press(0);
      expect(fan.pressProgress(0), progress, reason: '重复调用不应把进度抹回 0');
      expect(fan.pressedSequences, {0});
    });

    test('不同下标各自独立，互不覆盖', () {
      final fan = fanOf();
      fan.press(0);
      fan.press(2);
      expect(fan.pressedSequences, {0, 2});
      advance(fan, 0.2);
      expect(fan.pressedSequences, isEmpty);
    });

    test('越界下标直接忽略（手牌张数变化期间不会崩）', () {
      final fan = fanOf();
      fan.press(-1);
      fan.press(3);
      expect(fan.pressedSequences, isEmpty);
      // 合法下标照常生效。
      fan.press(2);
      expect(fan.pressedSequences, {2});
    });

    test('手牌变少时，落到界外的按压态一起清掉', () {
      final fan = fanOf([1000, 1001, 1002]);
      fan.press(2);
      expect(fan.pressedSequences, {2});

      fan.setCodes(const [1000, 1001]);
      expect(fan.pressedSequences, isEmpty);
    });

    test('按压曲线：1 → 0.94 → 1，两端回原尺寸、中点最深', () {
      expect(HandFanComponent.pressScaleFor(0), 1);
      expect(HandFanComponent.pressScaleFor(1), 1);
      expect(HandFanComponent.pressScaleFor(0.5), closeTo(0.94, 1e-9));
      expect(HandFanComponent.pressScaleFor(0.25), closeTo(0.97, 1e-9));
      expect(HandFanComponent.pressScaleFor(0.75), closeTo(0.97, 1e-9));
    });
  });

  group('悬停让位 setHover', () {
    test('可选中与已选中态独立，已选中使用更亮整卡高亮', () {
      final fan = fanOf();
      fan.setSelectable({0, 1});
      fan.setSelected({1});
      expect(fan.selectableSequences, {0, 1});
      expect(fan.selectedSequences, {1});
      fan.setSelected(const {});
      expect(fan.selectedSequences, isEmpty);
      expect(fan.selectableSequences, {0, 1});
    });

    test('悬停切换：hoveredIndex 跟随最新一张，离开清空', () {
      final fan = fanOf();
      expect(fan.hoveredIndex, isNull);

      fan.setHover(0);
      expect(fan.hoveredIndex, 0);

      fan.setHover(1);
      expect(fan.hoveredIndex, 1);
      advance(fan);
      expect(fan.hoveredIndex, 1);

      fan.setHover(null);
      expect(fan.hoveredIndex, isNull);
    });

    test('悬停不影响可选中描边 / 连锁角标 / 按压态', () {
      final fan = fanOf();
      fan.setSelectable({0, 2});
      fan.setChainOrders({1: 2}, failure: {1: ChainFailure.negated});

      fan.setHover(1);
      advance(fan);
      expect(fan.selectableSequences, {0, 2});
      expect(fan.pressedSequences, isEmpty);

      // 悬停换一张：这些状态都还是原样。
      fan.setHover(2);
      advance(fan);
      expect(fan.selectableSequences, {0, 2});
      expect(fan.pressedSequences, isEmpty);

      // 连锁角标走卡上的 setter，与位姿无关：悬停中写入/清空都不打架。
      fan.setChainOrders(const {});
      expect(fan.hoveredIndex, 2);

      // 悬停中的选中变化不会把悬停清掉（两条链路互不覆盖）。
      fan.setSelection({2});
      expect(fan.hoveredIndex, 2);
      fan.setSelection(const {});
      expect(fan.hoveredIndex, 2);

      // 反过来：清悬停也不动描边。
      fan.setHover(null);
      advance(fan);
      expect(fan.hoveredIndex, isNull);
      expect(fan.selectableSequences, {0, 2});
    });

    test('悬停让位：悬停那张抬起，左右相邻各让开 0.15 世界单位，其余不动', () {
      final fan = fanOf([1000, 1001, 1002, 1003, 1004]);
      final before = [for (var i = 0; i < 5; i++) fan.cardCenter(i)!];

      fan.setHover(1);
      advance(fan);

      // 悬停那张抬起（选中抬升之外，再 +0.48 世界单位这个量级）。
      expect(fan.cardCenter(1)!.y, greaterThan(before[1].y));
      // 左右相邻各向外让开 0.15：左减右加。
      expect(fan.cardCenter(0)!.x, closeTo(before[0].x - 0.15, 1e-6));
      expect(fan.cardCenter(2)!.x, closeTo(before[2].x + 0.15, 1e-6));
      // 更远的牌保持原样。
      expect(fan.cardCenter(3)!.x, closeTo(before[3].x, 1e-6));
      expect(fan.cardCenter(4)!.x, closeTo(before[4].x, 1e-6));
      expect(fan.cardCenter(3)!.y, closeTo(before[3].y, 1e-6));
      expect(fan.cardCenter(4)!.y, closeTo(before[4].y, 1e-6));
    });

    test('悬停换到另一张：让位跟着挪过去，旧的那张回原位', () {
      final fan = fanOf([1000, 1001, 1002, 1003, 1004]);
      final before = [for (var i = 0; i < 5; i++) fan.cardCenter(i)!];

      fan.setHover(1);
      advance(fan);
      fan.setHover(3);
      advance(fan);

      expect(fan.cardCenter(3)!.y, greaterThan(before[3].y));
      // 新的左右相邻：2 号现在在左边、4 号在右边。
      expect(fan.cardCenter(2)!.x, closeTo(before[2].x - 0.15, 1e-6));
      expect(fan.cardCenter(4)!.x, closeTo(before[4].x + 0.15, 1e-6));
      // 旧悬停位（1 号）与它的左邻（0 号）都回到原位。
      expect(fan.cardCenter(1)!.y, closeTo(before[1].y, 1e-6));
      expect(fan.cardCenter(0)!.x, closeTo(before[0].x, 1e-6));
    });

    test('悬停放大 32%，射线命中区域与卡宽同步变化', () {
      final fan = fanOf([1000]);
      final halfWidth = fan.cardSize(0).x * wpp / 2;
      expect(fan.hitTest(probe(fan, 0, halfWidth * 1.01)), isNull);
      fan.setHover(0);
      advance(fan);
      expect(fan.cardSize(0).x * wpp / 2, closeTo(halfWidth * 1.32, 1e-6));
      expect(fan.hitTest(probe(fan, 0, halfWidth * 1.079)), 0);
      expect(fan.hitTest(probe(fan, 0, halfWidth * 1.321)), isNull);
    });
  });
}
