/// 场上卡离场/受击轨迹的纯补间测试（不依赖 GPU）。
///
/// 轨迹与动画都在 ZoneGridComponent（场地逻辑）里，卡片本体只负责外观；
/// 所以这里直接用一个真实卡槽集合驱动组件层：applySnapshot 建卡、再给
/// 离场去向，逐帧 update 推进补间。
library;

import 'package:biz/duel/models/field_card.dart';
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
    ZoneGridComponent(slots: Field3DLayout.buildSlots(0), myController: 0);

void main() {
  group('送墓（02 行）', () {
    test('240ms 抛物线：半程抬到弧顶，落地缩到 60%', () {
      final field = layer();
      field.applySnapshot({'0_4_0': card('0_4_0', 1000)}, animateAdded: false);

      field.applySnapshot(const {}, exits: {'0_4_0': CardExit.grave});
      // 目标由卡槽决定，这里只验运动学：半程仍在飞且被抬起，240ms 后回收。
      field.update(0.12);
      final mid = field.at('0_4_0');
      expect(mid, isNotNull);
      expect(mid!.position.y, greaterThan(Field3DLayout.cardBaseY));
      field.update(0.12);
      expect(field.at('0_4_0'), isNull);
    });
  });

  group('受击滑退（07 行「命中 220ms」）', () {
    test('沿受击方向顶开后在 220ms 内回到原位', () {
      final field = layer();
      field.applySnapshot({'0_4_0': card('0_4_0', 1000)}, animateAdded: false);
      final cardViz = field.at('0_4_0')!;
      final base = cardViz.position.clone();

      field.shove('0_4_0', Vector3(1, 0, 0));
      field.update(0.11);
      expect(cardViz.position.x, closeTo(base.x + 0.30, 0.005));
      expect(cardViz.position.z, closeTo(base.z, 0.005));

      field.update(0.11);
      expect(cardViz.position.x, closeTo(base.x, 1e-6));
      expect(cardViz.position.z, closeTo(base.z, 1e-6));
    });
  });

  group('登场', () {
    test('appear：从 0.01 缩放到 1', () {
      final field = layer();
      field.applySnapshot({'0_4_0': card('0_4_0', 1000)});
      final cardViz = field.at('0_4_0')!;
      expect(cardViz.scale.x, lessThan(0.1));
      field.update(0.3);
      expect(cardViz.scale.x, closeTo(1, 1e-6));
    });
  });
}
