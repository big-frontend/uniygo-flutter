/// MSG_MOVE.reason 破坏分类与离场文案单元测试。
library;

import 'package:biz/duel/states/duel_board_state.dart';
import 'package:biz/duel/states/duel_log_state.dart';
import 'package:duelink/duelink.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MoveReason 位掩码模型', () {
    test('枚举位值可组合，inMask / hasMoveReason 判断正确', () {
      final effectDestroy = MoveReason.destroy | MoveReason.effect;
      expect(effectDestroy, 0x41);
      expect(effectDestroy.hasDestroyReason, isTrue);
      expect(effectDestroy.hasEffectReason, isTrue);
      expect(effectDestroy.hasBattleReason, isFalse);
      expect(MoveReason.destroy.inMask(effectDestroy), isTrue);
      expect(MoveReason.battle.inMask(effectDestroy), isFalse);
    });

    test('isFieldLocation 覆盖怪兽/魔陷/融合/灵摆区', () {
      expect(isFieldCardLocation(CARD_ZONE_MZONE), isTrue);
      expect(isFieldCardLocation(CARD_ZONE_SZONE), isTrue);
      expect(isFieldCardLocation(CARD_ZONE_FZONE), isTrue);
      expect(isFieldCardLocation(CARD_ZONE_PZONE), isTrue);
      expect(isFieldCardLocation(CARD_ZONE_HAND), isFalse);
      expect(isFieldCardLocation(CARD_ZONE_GRAVE), isFalse);
      expect(isFieldCardLocation(CARD_ZONE_DECK), isFalse);
    });

    test('hasNotableMoveReason 区分离场原因与普通移动', () {
      expect(0.hasNotableMoveReason, isFalse);
      expect((MoveReason.destroy | MoveReason.effect).hasNotableMoveReason, isTrue);
      expect(MoveReason.release.value.hasNotableMoveReason, isTrue);
      expect(
        (MoveReason.material | MoveReason.synchro).hasNotableMoveReason,
        isTrue,
      );
      expect(MoveReason.discard.value.hasNotableMoveReason, isTrue);
      expect(MoveReason.returned.value.hasNotableMoveReason, isTrue);
      expect(MoveReason.cost.value.hasNotableMoveReason, isTrue);
      expect(MoveReason.fusion.value.hasNotableMoveReason, isTrue);
    });
  });

  group('destroyKind', () {
    test('带 destroy 位即算破坏，不区分来源区域', () {
      expect(0.destroyKind, isNull);
      expect(MoveReason.destroy.value.destroyKind, CardDestroyKind.other);
      expect(
        (MoveReason.effect | MoveReason.destroy).destroyKind,
        CardDestroyKind.effect,
        reason: '手牌发动的卡被破坏同样算效果破坏',
      );
    });

    test('效果破坏 / 战斗破坏 / 代价破坏 / 其它破坏区分', () {
      expect(
        (MoveReason.effect | MoveReason.destroy).destroyKind,
        CardDestroyKind.effect,
      );
      expect(
        (MoveReason.battle | MoveReason.destroy).destroyKind,
        CardDestroyKind.battle,
      );
      expect(
        (MoveReason.battle.value |
                MoveReason.effect.value |
                MoveReason.destroy.value)
            .destroyKind,
        CardDestroyKind.battle,
        reason: '战斗破坏优先于效果破坏',
      );
      expect(
        (MoveReason.cost | MoveReason.destroy).destroyKind,
        CardDestroyKind.cost,
      );
      expect(
        MoveReason.destroy.value.destroyKind,
        CardDestroyKind.other,
      );
    });
  });

  group('CardMoveEvent / MsgMove 破坏派生字段', () {
    CardMoveEvent event({required int reason, required int fromLocation}) =>
        CardMoveEvent(
          id: 1,
          code: 6001,
          fromController: 0,
          fromLocation: fromLocation,
          fromSequence: 0,
          toController: 0,
          toLocation: CARD_ZONE_GRAVE,
          toSequence: 0,
          reason: reason,
        );

    test('CardMoveEvent 默认 reason=0 不是破坏', () {
      final e = event(reason: 0, fromLocation: CARD_ZONE_MZONE);
      expect(e.destroyKind, isNull);
      expect(e.isDestroyed, isFalse);
      expect(e.isBattleDestroyed, isFalse);
      expect(e.isEffectDestroyed, isFalse);
      expect(e.hasNotableMoveReason, isFalse);
    });

    test('CardMoveEvent 效果破坏 / 战斗破坏 getter 正确', () {
      final effect = event(
        reason: 65, // 0x41 = REASON_EFFECT | REASON_DESTROY
        fromLocation: CARD_ZONE_SZONE,
      );
      expect(effect.isDestroyed, isTrue);
      expect(effect.isEffectDestroyed, isTrue);
      expect(effect.isBattleDestroyed, isFalse);
      expect(effect.hasNotableMoveReason, isTrue);

      final battle = event(
        reason: 33, // 0x21 = REASON_BATTLE | REASON_DESTROY
        fromLocation: CARD_ZONE_MZONE,
      );
      expect(battle.isDestroyed, isTrue);
      expect(battle.isBattleDestroyed, isTrue);
      expect(battle.isEffectDestroyed, isFalse);
    });

    test('MsgMove 直接提供 fromField / toField / destroyKind', () {
      const move = MsgMove(
        code: 6001,
        from: CardLocation(
          controller: 0,
          location: CARD_ZONE_MZONE,
          sequence: 0,
        ),
        to: CardLocation(
          controller: 0,
          location: CARD_ZONE_GRAVE,
          sequence: 0,
          position: POS_FACEUP,
        ),
        reason: 65,
      );
      expect(move.fromField, isTrue);
      expect(move.toField, isFalse);
      expect(move.isDestroyed, isTrue);
      expect(move.isEffectDestroyed, isTrue);
      expect(move.hasNotableMoveReason, isTrue);

      // 手牌发动的卡被破坏同样是破坏。
      const handMove = MsgMove(
        code: 6001,
        from: CardLocation(
          controller: 0,
          location: CARD_ZONE_HAND,
          sequence: 1,
        ),
        to: CardLocation(
          controller: 0,
          location: CARD_ZONE_GRAVE,
          sequence: 0,
          position: POS_FACEUP,
        ),
        reason: 65,
      );
      expect(handMove.fromField, isFalse);
      expect(handMove.isDestroyed, isTrue);
      expect(handMove.isEffectDestroyed, isTrue);

      // 叠放素材不算破坏。
      const overlayMove = MsgMove(
        code: 6001,
        from: CardLocation(
          controller: 0,
          location: CARD_ZONE_MZONE,
          sequence: 0,
          isOverlay: true,
        ),
        to: CardLocation(
          controller: 0,
          location: CARD_ZONE_GRAVE,
          sequence: 0,
          position: POS_FACEUP,
        ),
        reason: 65,
      );
      expect(overlayMove.isDestroyed, isFalse);
      expect(overlayMove.destroyKind, isNull);
    });
  });

  group('describeDuelCardMove', () {
    String? describe({
      String name = '电子暗黑世界',
      int reason = 0,
      int toLocation = CARD_ZONE_GRAVE,
      int toPosition = POS_FACEUP,
    }) => describeDuelCardMove(
      name: name,
      reason: reason,
      toLocation: toLocation,
      toPosition: toPosition,
    );

    test('效果破坏送墓 / 战斗破坏除外 / 里侧除外', () {
      expect(
        describe(
          name: '墓穴的指名者',
          reason: MoveReason.effect | MoveReason.destroy,
        ),
        '墓穴的指名者 被效果破坏，送入墓地',
      );
      expect(
        describe(
          name: '青眼白龙',
          reason: MoveReason.battle | MoveReason.destroy,
          toLocation: CARD_ZONE_REMOVED,
        ),
        '青眼白龙 被战斗破坏，除外',
      );
      expect(
        describe(
          name: '青眼白龙',
          reason: MoveReason.battle | MoveReason.destroy,
          toLocation: CARD_ZONE_REMOVED,
          toPosition: POS_FACEDOWN,
        ),
        '青眼白龙 被战斗破坏，里侧除外',
      );
    });

    test('解放 / 丢弃 / 素材 / 返回 / 代价', () {
      expect(
        describe(name: '电子龙', reason: MoveReason.release.value),
        '电子龙 被解放',
      );
      expect(
        describe(name: '灰流丽', reason: MoveReason.discard.value),
        '灰流丽 被丢弃，送入墓地',
      );
      expect(
        describe(
          name: '黑魔术师',
          reason: MoveReason.material | MoveReason.fusion,
        ),
        '黑魔术师 作为素材，送入墓地',
      );
      expect(
        describe(
          name: '黑魔导女孩',
          reason: MoveReason.returned.value,
          toLocation: CARD_ZONE_HAND,
        ),
        '黑魔导女孩 返回手牌',
      );
      expect(
        describe(
          name: '黑魔导女孩',
          reason: MoveReason.returned.value,
          toLocation: CARD_ZONE_DECK,
        ),
        '黑魔导女孩 返回卡组',
      );
      expect(
        describe(
          name: '元素英雄 新宇侠',
          reason: MoveReason.returned.value,
          toLocation: CARD_ZONE_EXTRA,
        ),
        '元素英雄 新宇侠 返回额外卡组',
      );
      expect(
        describe(
          name: '电子龙',
          reason: MoveReason.cost.value,
          toLocation: CARD_ZONE_REMOVED,
        ),
        '电子龙 作为代价，除外',
      );
    });

    test('默认移动保持旧口径，未知去向返回 null', () {
      expect(describe(), '电子暗黑世界 送入墓地');
      expect(
        describe(
          toLocation: CARD_ZONE_REMOVED,
          toPosition: POS_FACEUP,
        ),
        '电子暗黑世界 除外',
      );
      expect(
        describe(toLocation: CARD_ZONE_MZONE, toPosition: POS_FACEUP),
        isNull,
      );
    });
  });
}
