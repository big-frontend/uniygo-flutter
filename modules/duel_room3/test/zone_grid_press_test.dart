/// 场上立牌点击即时反馈（按压缩放）的纯补间测试（不依赖 GPU）。
///
/// 3D 场地的卡是薄立牌、透视投影下又小，点下去没有反馈时像「点了个寂寞」。
/// 按压收在卡层的 [CardMotion.press]：scale 1 → 0.94 → 1（约 110ms）；
/// [ZoneGridComponent.pressKey] 只做 key 过滤与转发。这里用真实卡槽集合
/// 建卡，再逐帧 update 推进补间。
library;

import 'package:biz/duel/states/field_card.dart';
import 'package:duel_room3/field/components/card/card_state.dart';
import 'package:duel_room3/field/components/zone/zone_grid_component.dart';
import 'package:duel_room3/field/models/field_layout.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart';

FieldCard card(String key, int code, {int position = 1}) {
  final parts = key.split('_').map(int.parse).toList();
  return FieldCard(
    code: code,
    controller: parts[0],
    zone: parts[1],
    sequence: parts[2],
    position: position,
  );
}

ZoneGridComponent layer() =>
    ZoneGridComponent(slots: Field3DLayout.buildSlots(0));

void main() {
  group('pressKey（key 过滤）', () {
    test('不存在的 key / 空槽位静默忽略，不抛错也不影响在场的卡', () {
      final field = layer();
      field.applySnapshot({'0_4_0': card('0_4_0', 1000)}, animateAdded: false);

      expect(() => field.pressKey('9_9_9'), returnsNormally, reason: '非法 key');
      expect(
        () => field.pressKey('0_4_1'),
        returnsNormally,
        reason: '合法但空着的槽位',
      );
      expect(field.at('0_4_0')!.scale.x, closeTo(1, 1e-9));
    });
  });

  group('按压反馈（1 → 0.94 → 1，~110ms）', () {
    test('按下后 scale 变小（1 → 0.94）', () {
      final field = layer();
      field.applySnapshot({'0_4_0': card('0_4_0', 1000)}, animateAdded: false);
      final cardViz = field.at('0_4_0')!;
      expect(cardViz.scale.x, closeTo(1, 1e-9));

      field.pressKey('0_4_0');
      field.update(0.016);
      // 起步就小下去，但还没按到底。
      expect(cardViz.scale.x, lessThan(1));
      expect(cardViz.scale.x, greaterThan(0.94));

      // 再推到 45ms：正好按到底。
      field.update(0.029);
      expect(cardViz.scale.x, closeTo(0.94, 1e-6));
      expect(cardViz.scale.y, closeTo(0.94, 1e-6));
      expect(cardViz.scale.z, closeTo(0.94, 1e-6));
    });

    test('~150ms 后回到 1.0（不残留缩放）', () {
      final field = layer();
      field.applySnapshot({'0_4_0': card('0_4_0', 1000)}, animateAdded: false);
      final cardViz = field.at('0_4_0')!;

      field.pressKey('0_4_0');
      // 逐帧推进（TweenEngine3D 的 onComplete 新补间从下一帧才开始 tick，
      // 不能用一次大 dt 直接推到底）。
      for (var i = 0; i < 10; i++) {
        field.update(0.016); // 合计 ~160ms
      }
      expect(cardViz.scale.x, closeTo(1, 1e-6));
      expect(cardViz.scale.y, closeTo(1, 1e-6));
      expect(cardViz.scale.z, closeTo(1, 1e-6));
      expect(field.at('0_4_0'), isNotNull, reason: '按一下不能把卡弄丢');
    });

    test('按压中再点不叠加（幂等）', () {
      final field = layer();
      field.applySnapshot({'0_4_0': card('0_4_0', 1000)}, animateAdded: false);
      final cardViz = field.at('0_4_0')!;

      field.pressKey('0_4_0');
      field.update(0.02);
      final mid = cardViz.scale.x;
      expect(mid, lessThan(1));

      // 正在按下时再点：必须被忽略，不能把卡重新弹起来抖一下。
      field.pressKey('0_4_0');
      field.update(0.01);
      expect(cardViz.scale.x, lessThanOrEqualTo(mid));

      // 只播一轮：110ms 后收在 1.0。
      for (var i = 0; i < 10; i++) {
        field.update(0.01);
      }
      expect(cardViz.scale.x, closeTo(1, 1e-6));
    });
  });

  group('离场中的卡忽略按压', () {
    test('倒地（die）中：点按不改变离场时间轴', () {
      final control = layer();
      final pressed = layer();
      for (final field in [control, pressed]) {
        field.applySnapshot({
          '0_4_0': card('0_4_0', 1000),
        }, animateAdded: false);
        field.applySnapshot(const {}); // 没有离场落点 → 原地倒地
      }
      control.update(0.05);
      pressed.update(0.05);
      pressed.pressKey('0_4_0');
      for (var i = 0; i < 3; i++) {
        control.update(0.01);
        pressed.update(0.01);
      }

      final expected = control.at('0_4_0')!.scale.x;
      expect(expected, lessThan(0.95), reason: '倒地补间确实在缩小');
      expect(pressed.at('0_4_0')!.scale.x, closeTo(expected, 1e-9));
    });

    test('飞向墓地（playExit）中：点按不改变离场时间轴', () {
      final control = layer();
      final pressed = layer();
      for (final field in [control, pressed]) {
        field.applySnapshot({
          '0_4_0': card('0_4_0', 1000),
        }, animateAdded: false);
        field.playExit('0_4_0', CardExit.grave, Vector3.zero());
      }
      control.update(0.05);
      pressed.update(0.05);
      pressed.pressKey('0_4_0');
      for (var i = 0; i < 3; i++) {
        control.update(0.01);
        pressed.update(0.01);
      }

      final expected = control.at('0_4_0')!.scale.x;
      expect(expected, lessThan(1), reason: '离场补间确实在收束');
      expect(pressed.at('0_4_0')!.scale.x, closeTo(expected, 1e-9));
    });
  });
}
