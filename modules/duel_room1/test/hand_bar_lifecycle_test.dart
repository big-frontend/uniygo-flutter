/// 手牌组件生命周期回归测试。
///
/// 背景：HandFanComponent 曾在 add(卡) 后同一帧 updateContent，而卡体/装饰
/// 子组件在异步 onLoad 才创建（LateInitializationError）。现在手牌直接持有
/// [CardComponent]，卡片在上屏前也能安全接收全部显示状态。
/// 本测试不挂载组件、不依赖游戏实例，直接驱动公开 API 验证时序安全。
library;

import 'package:duel_room1/field/components/hand_fan/hand_fan_component.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('队友上场的未知手牌显示卡背，公开后切回正面', () {
    final bar = HandFanComponent(isSelfSide: true);
    void snapshot(List<int> codes, {bool faceUp = true}) => bar.applyState(
      codes: codes,
      faceUp: faceUp,
      selectedIndex: null,
      highlightedIndices: const {},
      checkedIndices: const {},
      chainOrderByIndex: const {},
      shuffleTick: 0,
    );
    snapshot([1001, 0]);
    expect(bar.cardOf(0)!.faceDown, isFalse);
    expect(bar.cardOf(1)!.faceDown, isTrue);
    snapshot([0, 1002]);
    expect(bar.cardOf(0)!.faceDown, isTrue);
    expect(bar.cardOf(1)!.faceDown, isFalse);
    snapshot([1001, 1002], faceUp: false);
    expect(bar.cardOf(0)!.faceDown, isTrue);
    expect(bar.cardOf(1)!.faceDown, isTrue);
  });
  group('手牌组件生命周期（挂载前安全）', () {
    void apply(
      HandFanComponent bar,
      int count, {
      int? selected,
      Map<int, int> chain = const {},
    }) => bar.applyState(
      codes: List.filled(count, 0),
      faceUp: false,
      selectedIndex: selected,
      highlightedIndices: const {},
      checkedIndices: const {},
      chainOrderByIndex: chain,
      shuffleTick: 0,
    );

    test('HandFanComponent 构造后即可 applyState（不等 onLoad）', () {
      final bar = HandFanComponent(isSelfSide: true);
      // faceUp=false：不触发卡图加载（该路径需要游戏实例，挂载前不可用）。
      expect(
        () => apply(bar, 1, selected: 0, chain: const {0: 1}),
        returnsNormally,
      );
      // 状态变化（选中→取消、连锁清除）也不应抛异常。
      expect(() => apply(bar, 1), returnsNormally);
      expect(() => bar.cardSlotRect(0), returnsNormally);
    });

    test('HandFanComponent applyState 增删卡/隐藏揭示不抛异常', () {
      final bar = HandFanComponent(isSelfSide: false);
      expect(() => apply(bar, 5), returnsNormally);
      // 抽卡隐藏/揭示流程。
      final concealed = bar.concealTrailing(2);
      expect(concealed, [3, 4]);
      expect(() => bar.reveal(3), returnsNormally);
      // 减卡（丢手）后再增卡。
      expect(() => apply(bar, 3), returnsNormally);
      expect(() => apply(bar, 6), returnsNormally);
      expect(() => bar.revealAll(), returnsNormally);
    });
  });
}
