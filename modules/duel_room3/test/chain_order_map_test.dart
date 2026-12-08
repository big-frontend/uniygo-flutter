/// 连锁序号映射（场上卡槽 / 手牌 / 区域堆）的纯函数断言。
///
/// 断言重点不是「能不能算出来」，而是四条容易被无意改坏的约定：
/// 1. 序号从 1 起，等于入链下标 + 1；
/// 2. 同一显示目标多次入链取**最后一次**（后入链序号更大，显示后者）；
/// 3. 归属由 myController 决定（`self_`/`opp_` 前缀，手牌侧别由参数固定）；
/// 4. 三份映射各自只认自己的 key 空间，互不串味。
library;

import 'package:biz/duel/states/duel_chain_state.dart';
import 'package:duel_room3/field/util/chain_order_map.dart';
import 'package:duelink/duelink.dart'
    show
        CARD_ZONE_DECK,
        CARD_ZONE_EXTRA,
        CARD_ZONE_FZONE,
        CARD_ZONE_GRAVE,
        CARD_ZONE_HAND,
        CARD_ZONE_MZONE,
        CARD_ZONE_REMOVED,
        CARD_ZONE_SZONE;
import 'package:flutter_test/flutter_test.dart';

/// 造一环连锁：默认是「我方怪兽区 0 号位」，每个用例只写差异部分。
ChainLink link({
  int code = 1000,
  int controller = 0,
  int zone = CARD_ZONE_MZONE,
  int sequence = 0,
}) => ChainLink(
  code: code,
  controller: controller,
  zone: zone,
  sequence: sequence,
);

void main() {
  group('chainOrderByZoneKey', () {
    test('空连锁返回空映射', () {
      expect(chainOrderByZoneKey(const <ChainLink>[]), isEmpty);
    });

    test('场上槽位 key 为 controller_zone_sequence，序号从 1 起', () {
      final order = chainOrderByZoneKey([
        link(zone: CARD_ZONE_MZONE, sequence: 2),
        link(controller: 1, zone: CARD_ZONE_SZONE, sequence: 0),
      ]);
      expect(order, {'0_4_2': 1, '1_8_0': 2});
    });

    test('同一槽位两次入链取最后一次（后入链序号更大）', () {
      final order = chainOrderByZoneKey([
        link(zone: CARD_ZONE_MZONE, sequence: 2, code: 111),
        link(zone: CARD_ZONE_MZONE, sequence: 2, code: 222),
      ]);
      expect(order['0_4_2'], 2);
      expect(order, hasLength(1));
    });

    test('不按 zone 过滤：手牌/区域堆也落自己的 key，且不与场上槽位撞车', () {
      final order = chainOrderByZoneKey([
        link(zone: CARD_ZONE_HAND, sequence: 1),
        link(zone: CARD_ZONE_GRAVE, sequence: 0),
      ]);
      expect(order, {'0_2_1': 1, '0_16_0': 2});
      // 场上 2 号位（0_4_2）没有被这些 link 占用
      expect(order.containsKey('0_4_2'), isFalse);
    });

    test('场地魔法 FZONE 归一化为魔陷区 5 号位（与 3D 槽位 key 对齐）', () {
      final order = chainOrderByZoneKey([
        link(controller: 1, zone: CARD_ZONE_FZONE, sequence: 0),
      ]);
      expect(order, {'1_8_5': 1});
      // 原始 zone 位不应出现在 key 里，否则 3D 卡槽永远查不到角标
      expect(order.containsKey('1_256_0'), isFalse);
    });
  });

  group('chainOrderByHandSequence', () {
    test('空连锁返回空映射', () {
      expect(
        chainOrderByHandSequence(
          const <ChainLink>[],
          controller: 0,
          myController: 0,
        ),
        isEmpty,
      );
    });

    test('只收手牌，且按 controller 分侧（对方手牌同样要有序号）', () {
      final chains = [
        link(zone: CARD_ZONE_MZONE, sequence: 3), // 场上卡：不该混进手牌映射
        link(zone: CARD_ZONE_HAND, sequence: 1),
        link(zone: CARD_ZONE_GRAVE, sequence: 0), // 墓地：不该混进手牌映射
        link(controller: 1, zone: CARD_ZONE_HAND, sequence: 3),
      ];

      expect(chainOrderByHandSequence(chains, controller: 0, myController: 0), {
        1: 2,
      });
      // 非己方 controller：序号仍是它在整条连锁里的位置（此处是第 4 环）
      expect(chainOrderByHandSequence(chains, controller: 1, myController: 0), {
        3: 4,
      });
    });

    test('同一下标两次入链取最后一次', () {
      final order = chainOrderByHandSequence(
        [
          link(zone: CARD_ZONE_HAND, sequence: 1),
          link(zone: CARD_ZONE_HAND, sequence: 1),
        ],
        controller: 0,
        myController: 0,
      );
      expect(order, {1: 2});
    });

    test('侧别只由 controller 决定，myController 不参与过滤', () {
      final chains = [link(controller: 1, zone: CARD_ZONE_HAND, sequence: 3)];
      // 两个 myController 取到同一侧：手牌下标不带 controller，侧别只能由
      // controller 参数固定；myController 仅用于调用点声明「我是哪一方」。
      expect(chainOrderByHandSequence(chains, controller: 1, myController: 0), {
        3: 1,
      });
      expect(chainOrderByHandSequence(chains, controller: 1, myController: 1), {
        3: 1,
      });
    });

    test('controller 无匹配时返回空映射', () {
      final order = chainOrderByHandSequence(
        [link(controller: 0, zone: CARD_ZONE_HAND, sequence: 2)],
        controller: 2,
        myController: 0,
      );
      expect(order, isEmpty);
    });
  });

  group('chainOrderByPileLabel', () {
    test('空连锁返回空映射', () {
      expect(
        chainOrderByPileLabel(const <ChainLink>[], myController: 0),
        isEmpty,
      );
    });

    test('墓地/除外/额外/卡组落到己方 label，序号按入链顺序', () {
      final order = chainOrderByPileLabel([
        link(controller: 0, zone: CARD_ZONE_GRAVE, sequence: 2),
        link(controller: 2, zone: CARD_ZONE_REMOVED, sequence: 0),
        link(controller: 0, zone: CARD_ZONE_EXTRA, sequence: 0),
        link(controller: 2, zone: CARD_ZONE_DECK, sequence: 0),
      ], myController: 0);
      expect(order, {
        'self_grave': 1,
        'opp_removed': 2,
        'self_extra': 3,
        'opp_deck': 4,
      });
    });

    test('镜像座位（myController=1）时 self/opp 前缀自动对调', () {
      final order = chainOrderByPileLabel([
        link(controller: 1, zone: CARD_ZONE_GRAVE, sequence: 0),
        link(controller: 0, zone: CARD_ZONE_GRAVE, sequence: 0),
      ], myController: 1);
      expect(order, {'self_grave': 1, 'opp_grave': 2});
    });

    test('非己方 controller 落到 opp_ 前缀', () {
      final order = chainOrderByPileLabel([
        link(controller: 1, zone: CARD_ZONE_REMOVED, sequence: 0),
      ], myController: 0);
      expect(order, {'opp_removed': 1});
    });

    test('同一区域堆多环连锁取最后一次', () {
      final order = chainOrderByPileLabel([
        link(controller: 0, zone: CARD_ZONE_GRAVE, sequence: 0, code: 111),
        link(controller: 0, zone: CARD_ZONE_GRAVE, sequence: 1, code: 222),
        link(controller: 0, zone: CARD_ZONE_GRAVE, sequence: 2, code: 333),
      ], myController: 0);
      expect(order, {'self_grave': 3});
    });

    test('场上/手牌位置不落区域堆 label', () {
      final order = chainOrderByPileLabel([
        link(controller: 0, zone: CARD_ZONE_MZONE, sequence: 0),
        link(controller: 0, zone: CARD_ZONE_HAND, sequence: 1),
      ], myController: 0);
      expect(order, isEmpty);
    });
  });
}
