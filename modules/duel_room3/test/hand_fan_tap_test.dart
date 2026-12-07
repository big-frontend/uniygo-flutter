/// 手牌点击派发：拾取与派发都收在 [CardComponent] 里，扇形只负责
/// 「从最上层往下问」和「把卡翻成手牌下标」。
library;

import 'package:duel_room3/field/components/hand_fan/hand_fan_component.dart';
import 'package:duel_room3/field/util/raycast_3d.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart';

/// 构造一个手牌扇形。
///
/// 走 [HandFanComponent.setCodes]（而不是构造时直接传 codes）：`setCodes`
/// 会跑一遍排版，把每张卡的位姿算出来；只构造不排版的话卡都叠在原点，
/// 拾取无从谈起。
HandFanComponent fanOf(List<int> codes) {
  final fan = HandFanComponent(
    codes: const [],
    worldPerDesignPx: 0.002,
    selfSide: true,
  );
  fan.setCodes(codes);
  return fan;
}

/// 从正前方（+Z）垂直打向某张卡中心的射线。
Ray3D rayToCenter(HandFanComponent fan, int index) {
  final center = fan.cardCenter(index)!;
  return Ray3D(
    origin: center + Vector3(0, 0, 0.5),
    direction: Vector3(0, 0, -1),
  );
}

void main() {
  group('HandFanComponent 点击派发', () {
    test('构造时就把卡号建进实体，不必再 setCodes 一次', () {
      final fan = HandFanComponent(
        codes: const [11, 22, 33],
        worldPerDesignPx: 0.002,
        selfSide: true,
      );
      expect(fan.cardCount, 3);
    });

    test('命中卡片 → 卡自己派发「下标 + 卡号」', () {
      final fan = fanOf([11]);
      final taps = <(int, int)>[];
      fan.onCardTap = (seq, code) => taps.add((seq, code));

      expect(fan.tapAt(rayToCenter(fan, 0)), 0);
      expect(taps, [(0, 11)]);
    });

    test('同一批卡换序会走重排路径，下标对应新顺序', () {
      final fan = fanOf([11, 22, 33]);
      fan.setCodes([33, 11, 22]);
      expect(fan.codes, [33, 11, 22]);
    });

    test('卡号变更后派发的是新卡号，不是构造时冻结的', () {
      final fan = fanOf([11]);
      final taps = <(int, int)>[];
      fan.onCardTap = (seq, code) => taps.add((seq, code));

      fan.setCodes([44]);
      expect(fan.tapAt(rayToCenter(fan, 0)), 0);
      expect(taps, [(0, 44)]);
    });

    test('射线没打到牌 → 返回 null，不触发回调', () {
      final fan = fanOf([11]);
      var calls = 0;
      fan.onCardTap = (_, _) => calls++;

      final miss = Ray3D(
        origin: Vector3(10, 10, 0.5),
        direction: Vector3(0, 0, -1),
      );
      expect(fan.tapAt(miss), isNull);
      expect(calls, 0);
      // 纯查询同样不命中。
      expect(fan.hitTest(miss), isNull);
    });

    test('没有监听器时 tapAt 仍然可用，只是不派发', () {
      final fan = fanOf([11]);
      expect(fan.tapAt(rayToCenter(fan, 0)), 0);
    });
  });
}
