/// 场上卡离场/受击轨迹的纯补间测试（不依赖 GPU）。
///
/// 轨迹与动画都在 ZoneGridComponent（场地逻辑）里，卡片本体只负责外观；
/// 所以这里直接用一个真实卡槽集合驱动组件层：applySnapshot 建卡、再给
/// 离场去向，逐帧 update 推进补间。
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

  group('Link 素材（同帧两张离场 + 新卡落 EMZ）', () {
    test('素材送墓后不再留在场上（后续快照对账也不复活）', () {
      final field = layer();
      field.applySnapshot({
        '0_4_0': card('0_4_0', 70095154),
        '0_4_1': card('0_4_1', 19715246, position: 4),
        '0_4_2': card('0_4_2', 70095154),
      }, animateAdded: false);
      expect(field.at('0_4_1'), isNotNull);
      expect(field.at('0_4_2'), isNotNull);

      // 真实对局里素材的离场没有专门轨迹（biz 只保留最后一条移动事件），
      // 走「原地倒地」；下一帧 MSG_UPDATE_DATA 还会再推一次同样的快照。
      for (var frame = 0; frame < 3; frame++) {
        field.applySnapshot({
          '0_4_0': card('0_4_0', 70095154),
          '0_4_6': card('0_4_6', 46724542),
        });
        for (var i = 0; i < 20; i++) {
          field.update(0.016);
        }
      }
      expect(field.at('0_4_1'), isNull, reason: '素材 s1 必须摘掉');
      expect(field.at('0_4_2'), isNull, reason: '素材 s2 必须摘掉');
      expect(field.at('0_4_0'), isNotNull);
      expect(field.at('0_4_6'), isNotNull);
    });
  });

  group('槽位复用（离场演出没播完又来了新卡）', () {
    test('旧补间收尾不会把新卡摘掉', () {
      final field = layer();
      field.applySnapshot({'0_4_0': card('0_4_0', 1000)}, animateAdded: false);

      // 旧卡离场：开始倒地，此时还没收尾。
      field.applySnapshot(const {});
      // 同一槽位立刻来了新卡（回手再上场）。
      field.applySnapshot({'0_4_0': card('0_4_0', 2000)});
      final now = field.at('0_4_0');
      expect(now, isNotNull);
      expect(now!.code, 2000, reason: '槽位上必须是新卡，不能叠两张');

      // 旧补间收尾（0.45s）之后，新卡仍在。
      for (var i = 0; i < 60; i++) {
        field.update(0.016);
      }
      expect(field.at('0_4_0'), isNotNull, reason: '新卡被旧补间误删');
      expect(field.at('0_4_0')!.code, 2000);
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
