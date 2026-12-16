/// 手牌组件生命周期回归测试。
///
/// 背景：HandFanComponent 曾在 add(卡) 后同一帧 updateContent，而卡体/装饰
/// 子组件在异步 onLoad 才创建（LateInitializationError）。现在手牌直接持有
/// [CardComponent]，卡片在上屏前也能安全接收全部显示状态。
/// 本测试不挂载组件、不依赖游戏实例，直接驱动公开 API 验证时序安全。
library;

import 'package:duel_room1/field/components/hand_fan/hand.dart';
import 'package:duel_room1/field/components/hand_fan/hand_fan_component.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('手牌组件生命周期（挂载前安全）', () {
    HandSnapshot snap(
      int count, {
      int? selected,
      Map<int, int> chain = const {},
    }) => HandSnapshot(
      codes: List.filled(count, 0),
      faceUp: false,
      selectedIndex: selected,
      highlightedIndices: const {},
      checkedIndices: const {},
      chainOrderByIndex: chain,
      shuffleTick: 0,
    );

    test('HandFanComponent 构造后即可 applySnapshot（不等 onLoad）', () {
      final bar = HandFanComponent(isSelfSide: true);
      // faceUp=false：不触发卡图加载（该路径需要游戏实例，挂载前不可用）。
      expect(
        () => bar.applySnapshot(snap(1, selected: 0, chain: const {0: 1})),
        returnsNormally,
      );
      // 状态变化（选中→取消、连锁清除）也不应抛异常。
      expect(() => bar.applySnapshot(snap(1)), returnsNormally);
      expect(() => bar.cardSlotRect(0), returnsNormally);
    });

    test('HandFanComponent applySnapshot 增删卡/隐藏揭示不抛异常', () {
      final bar = HandFanComponent(isSelfSide: false);
      expect(() => bar.applySnapshot(snap(5)), returnsNormally);
      // 抽卡隐藏/揭示流程。
      final concealed = bar.concealTrailing(2);
      expect(concealed, [3, 4]);
      expect(() => bar.reveal(3), returnsNormally);
      // 减卡（丢手）后再增卡。
      expect(() => bar.applySnapshot(snap(3)), returnsNormally);
      expect(() => bar.applySnapshot(snap(6)), returnsNormally);
      expect(() => bar.revealAll(), returnsNormally);
    });
  });
}
