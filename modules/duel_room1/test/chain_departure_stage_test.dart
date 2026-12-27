import 'package:biz/duel/states/duel_board_state.dart';
import 'package:biz/duel/states/duel_chain_state.dart';
import 'package:biz/duel/states/field_card.dart';
import 'package:biz/util/chain_departure_stage.dart';
import 'package:duelink/duelink.dart'
    show
        CARD_ZONE_FZONE,
        CARD_ZONE_GRAVE,
        CARD_ZONE_HAND,
        CARD_ZONE_MZONE,
        CARD_ZONE_REMOVED,
        CARD_ZONE_SZONE;
import 'package:flutter_test/flutter_test.dart';

CardMoveEvent _move({
  required int id,
  required int code,
  required int fromLocation,
  required int toLocation,
  int fromSeq = 0,
  int toSeq = 0,
  int controller = 0,
}) => CardMoveEvent(
  id: id,
  code: code,
  fromController: controller,
  fromLocation: fromLocation,
  fromSequence: fromSeq,
  toController: controller,
  toLocation: toLocation,
  toSequence: toSeq,
);

void main() {
  test('连锁中的手牌正常召唤立即显示在场上', () {
    final stage = ChainDepartureStage();
    const chain = DuelChainState(
      chains: [
        ChainLink(code: 111, controller: 0, zone: CARD_ZONE_HAND, sequence: 0),
      ],
    );
    stage.update(
      board: const DuelBoardState(selfHand: [111]),
      chain: chain,
    );
    const card = FieldCard(
      code: 111,
      controller: 0,
      zone: CARD_ZONE_MZONE,
      sequence: 0,
    );
    stage.update(
      board: DuelBoardState(
        fieldCards: const {'0_4_0': card},
        cardMoveTick: 1,
        cardMoveEvent: _move(
          id: 1,
          code: 111,
          fromLocation: CARD_ZONE_HAND,
          toLocation: CARD_ZONE_MZONE,
        ),
      ),
      chain: chain,
    );
    expect(stage.displayBoard.selfHand, isEmpty);
    expect(stage.displayBoard.fieldCards['0_4_0'], card);
  });

  for (final combineChainingAndMove in [false, true]) {
    test('手牌效果丢弃另一张卡：只暂存弃牌，不重复发动卡（合并快照=$combineChainingAndMove）', () {
      final stage = ChainDepartureStage();
      const before = DuelBoardState(selfHand: [111, 222, 333]);
      const link = ChainLink(
        code: 222,
        controller: 0,
        zone: CARD_ZONE_HAND,
        sequence: 1,
      );
      const chaining = DuelChainState(chains: [link]);
      stage.update(board: before, chain: const DuelChainState());
      if (!combineChainingAndMove) {
        stage.update(board: before, chain: chaining);
      }
      final move = _move(
        id: 1,
        code: 111,
        fromLocation: CARD_ZONE_HAND,
        toLocation: CARD_ZONE_GRAVE,
      );
      final after = before.copyWith(
        selfHand: [222, 333],
        selfGrave: 1,
        selfGraveCodes: [111],
        cardMoveTick: 1,
        cardMoveEvent: move,
      );
      stage.update(board: after, chain: chaining);
      expect(stage.displayBoard.selfHand, [111, 222, 333]);
      expect(
        stage.displayBoard.selfHand.where((code) => code == 222),
        hasLength(1),
      );
      expect(stage.displayHandIndex(0, 0), 1);
      expect(stage.takeDeferredMoveEvent(move), isTrue);
      stage.update(
        board: after,
        chain: const DuelChainState(chains: [link], chainSealed: true),
      );
      stage.tick(ChainDepartureStage.costLinger + 0.05);
      expect(stage.displayBoard.selfHand, [222, 333]);
      expect(stage.displayBoard.selfGraveCodes, [111]);
      expect(stage.takeReleasedMoves().map((move) => move.id), [1]);
    });
  }

  test('无移动事件时按明牌差异暂存弃牌，不将仍在手中的发动卡插回', () {
    final stage = ChainDepartureStage();
    const before = DuelBoardState(selfHand: [111, 222, 333]);
    const chaining = DuelChainState(
      chains: [
        ChainLink(code: 222, controller: 0, zone: CARD_ZONE_HAND, sequence: 1),
      ],
    );
    stage.update(board: before, chain: const DuelChainState());
    stage.update(board: before, chain: chaining);
    stage.update(
      board: before.copyWith(
        selfHand: [222, 333],
        selfGrave: 1,
        selfGraveCodes: [111],
      ),
      chain: chaining,
    );
    expect(stage.displayBoard.selfHand, [111, 222, 333]);
  });

  test('丢弃同名卡时以移动事件下标为准，保留原手牌顺序', () {
    final stage = ChainDepartureStage();
    const before = DuelBoardState(selfHand: [222, 111, 222, 333]);
    const chaining = DuelChainState(
      chains: [
        ChainLink(code: 222, controller: 0, zone: CARD_ZONE_HAND, sequence: 0),
      ],
    );
    stage.update(board: before, chain: const DuelChainState());
    stage.update(board: before, chain: chaining);
    final move = _move(
      id: 1,
      code: 222,
      fromLocation: CARD_ZONE_HAND,
      toLocation: CARD_ZONE_GRAVE,
      fromSeq: 2,
    );
    stage.update(
      board: before.copyWith(
        selfHand: [222, 111, 333],
        cardMoveTick: 1,
        cardMoveEvent: move,
      ),
      chain: chaining,
    );
    expect(stage.displayBoard.selfHand, [222, 111, 222, 333]);
    expect(stage.displayHandIndex(0, 0), 0);
    expect(stage.displayHandIndex(0, 2), 3);
    expect(stage.takeDeferredMoveEvent(move), isTrue);
  });

  test('对方手牌效果丢弃另一张隐藏卡，按移动下标暂存并保持卡号隐藏', () {
    final stage = ChainDepartureStage();
    const before = DuelBoardState(opponentHand: [0, 0, 0]);
    const chaining = DuelChainState(
      chains: [
        ChainLink(code: 222, controller: 1, zone: CARD_ZONE_HAND, sequence: 1),
      ],
    );
    stage.update(board: before, chain: const DuelChainState());
    stage.update(board: before, chain: chaining);
    final move = _move(
      id: 1,
      code: 0,
      fromLocation: CARD_ZONE_HAND,
      toLocation: CARD_ZONE_GRAVE,
      controller: 1,
    );
    stage.update(
      board: before.copyWith(
        opponentHand: [0, 0],
        cardMoveTick: 1,
        cardMoveEvent: move,
      ),
      chain: chaining,
    );
    expect(stage.displayBoard.opponentHand, [0, 0, 0]);
    expect(stage.displayHandIndex(1, 0), 1);
    expect(stage.takeDeferredMoveEvent(move), isTrue);
  });

  for (final failure in ChainFailure.values) {
    test('场上卡 $failure：下一帧带着 BAN 起飞，源槽位标记清除且不重新挂回', () {
      final stage = ChainDepartureStage();
      const card = FieldCard(
        code: 10,
        controller: 0,
        zone: CARD_ZONE_SZONE,
        sequence: 0,
      );
      const board = DuelBoardState(fieldCards: {'0_8_0': card});
      const link = ChainLink(
        code: 10,
        controller: 0,
        zone: CARD_ZONE_SZONE,
        sequence: 0,
      );
      stage.update(board: board, chain: const DuelChainState());
      stage.update(
        board: board,
        chain: const DuelChainState(chains: [link]),
      );
      final move = _move(
        id: 1,
        code: 10,
        fromLocation: CARD_ZONE_SZONE,
        toLocation: CARD_ZONE_GRAVE,
      );
      final moved = board.copyWith(
        fieldCards: const {},
        selfGrave: 1,
        selfGraveCodes: [10],
        cardMoveTick: 1,
        cardMoveEvent: move,
      );
      stage.update(
        board: moved,
        chain: const DuelChainState(chains: [link]),
      );
      final failed = DuelChainState(
        chains: [
          link.copyWith(
            negated: failure == ChainFailure.negated,
            disabled: failure == ChainFailure.disabled,
          ),
        ],
      );
      stage.update(board: moved, chain: failed);
      expect(stage.failureMaps(0).field['0_8_0'], failure);

      final result = stage.tick(0.02);
      expect(result.failureChanged, isTrue);
      expect(stage.failureMaps(0).field, isEmpty, reason: '放行后清理源槽位覆盖层');
      expect(stage.takeReleasedMoves().single.id, move.id);
      final mark = stage.takeReleasedMark(move.id);
      expect(mark?.failure, failure);
      expect(mark?.sequence, 1);
      final fieldMark = stage.releasedFieldMarkFor('0_8_0');
      expect(fieldMark?.failure, failure, reason: '离场飞行途中继续携带 BAN');
      expect(fieldMark?.sequence, 1, reason: '离场飞行途中继续携带连锁序号');
      stage.update(board: moved, chain: failed);
      expect(stage.failureMaps(0).field, isEmpty);
      expect(stage.releasedFieldMarkFor('0_8_0'), isNull);
    });

    for (final zone in [CARD_ZONE_SZONE, CARD_ZONE_HAND]) {
      test('$failure 连锁结束后立即移出 $zone：下一帧带着 BAN 起飞并清标', () {
        final stage = ChainDepartureStage();
        final board = DuelBoardState(
          cardMoveTick: 1,
          selfHand: zone == CARD_ZONE_HAND ? [10, 20] : const [],
          fieldCards: zone == CARD_ZONE_SZONE
              ? const {
                  '0_8_0': FieldCard(
                    code: 10,
                    controller: 0,
                    zone: CARD_ZONE_SZONE,
                    sequence: 0,
                  ),
                }
              : const {},
          selfGrave: zone == CARD_ZONE_GRAVE ? 1 : 0,
          selfGraveCodes: zone == CARD_ZONE_GRAVE ? [10] : const [],
        );
        stage.update(board: board, chain: const DuelChainState());
        final failed = DuelChainState(
          chainSealed: true,
          chains: [
            ChainLink(
              code: 10,
              controller: 0,
              zone: zone,
              sequence: 0,
              negated: failure == ChainFailure.negated,
              disabled: failure == ChainFailure.disabled,
            ),
          ],
        );
        stage.update(board: board, chain: failed);
        stage.update(board: board, chain: const DuelChainState());
        final initial = stage.failureMaps(0);
        expect(
          [...initial.field.values, ...initial.selfHand.values],
          [failure],
        );
        final move = _move(
          id: 1,
          code: 10,
          fromLocation: zone,
          toLocation: CARD_ZONE_MZONE,
          toSeq: 1,
        );
        final moved = board.copyWith(
          selfHand: zone == CARD_ZONE_HAND ? [20] : const [],
          fieldCards: const {
            '0_4_1': FieldCard(
              code: 10,
              controller: 0,
              zone: CARD_ZONE_MZONE,
              sequence: 1,
            ),
          },
          selfGrave: 0,
          selfGraveCodes: const [],
          cardMoveTick: 2,
          cardMoveEvent: move,
        );
        stage.update(board: moved, chain: const DuelChainState());
        expect(stage.takeDeferredMoveEvent(move), isTrue);
        expect(stage.displayBoard.fieldCards.containsKey('0_4_1'), isFalse);
        final result = stage.tick(.02);
        expect(result.failureChanged, isTrue);
        expect(stage.takeReleasedMoves().single.id, move.id);
        final mark = stage.takeReleasedMark(move.id);
        expect(mark?.failure, failure);
        expect(mark?.sequence, 1);
        expect(stage.displayBoard, same(moved));
        expect(stage.failureMaps(0).field, isEmpty);
        expect(stage.failureMaps(0).selfHand, isEmpty);
        expect(stage.takeDeferredMoveEvent(move), isFalse);
        if (zone == CARD_ZONE_SZONE) {
          expect(stage.releasedFieldMarkFor('0_8_0')?.failure, failure);
          expect(stage.releasedFieldMarkFor('0_8_0')?.sequence, 1);
        }
      });
    }
  }

  test('手牌发动（自身送墓代价）：离场先压住，结算成功后才放行并补播飞牌', () {
    final stage = ChainDepartureStage();
    const board0 = DuelBoardState(
      myController: 0,
      selfHand: [111, 222, 333],
      opponentHand: [0, 0],
    );
    stage.update(board: board0, chain: const DuelChainState());
    expect(stage.displayBoard.selfHand, [111, 222, 333]);

    const link = ChainLink(
      code: 222,
      controller: 0,
      zone: CARD_ZONE_HAND,
      sequence: 1,
    );
    stage.update(
      board: board0,
      chain: const DuelChainState(chains: [link]),
    );
    final move = _move(
      id: 1,
      code: 222,
      fromLocation: CARD_ZONE_HAND,
      toLocation: CARD_ZONE_GRAVE,
      fromSeq: 1,
    );
    final board1 = board0.copyWith(
      selfHand: [111, 333],
      selfGrave: 1,
      selfGraveCodes: [222],
      cardMoveTick: 1,
      cardMoveEvent: move,
    );
    final u1 = stage.update(
      board: board1,
      chain: const DuelChainState(chains: [link]),
    );
    expect(u1.displayChanged, isTrue);
    // 权威手牌已少一张，但展示手牌仍把 222 留在原位；墓地计数/顶牌未变。
    expect(stage.displayBoard.selfHand, [111, 222, 333]);
    expect(stage.displayBoard.selfGrave, 0);
    expect(stage.displayBoard.selfGraveCodes, isEmpty);
    expect(stage.takeDeferredMoveEvent(move), isTrue);

    // 连锁开始结算：仍压住（还没轮到这个环的成败）。
    stage.update(
      board: board1,
      chain: const DuelChainState(chains: [link], chainSealed: true),
    );
    stage.tick(0.5);
    expect(stage.displayBoard.selfHand, [111, 222, 333]);

    // 该环结算完成：短暂停留后放行。
    stage.update(
      board: board1,
      chain: const DuelChainState(
        chains: [
          ChainLink(
            code: 222,
            controller: 0,
            zone: CARD_ZONE_HAND,
            sequence: 1,
            solved: true,
          ),
        ],
        chainSealed: true,
      ),
    );
    stage.tick(0.02);
    expect(stage.displayBoard.selfHand, [111, 333]);
    expect(stage.displayBoard.selfGrave, 1);
    expect(stage.displayBoard.selfGraveCodes, [222]);
    expect(stage.takeReleasedMoves().map((e) => e.id), [1]);
    final mark = stage.takeReleasedMark(1);
    expect(mark?.failure, isNull);
    expect(mark?.sequence, 1, reason: '结算成功的连锁卡离场也要带连锁序号');
  });

  test('效果被无效：从失败消息起就挂 BAN 标记，下一帧立即放行且标记不残留', () {
    final stage = ChainDepartureStage();
    const board0 = DuelBoardState(myController: 0, selfHand: [111, 222]);
    stage.update(board: board0, chain: const DuelChainState());
    const link = ChainLink(
      code: 222,
      controller: 0,
      zone: CARD_ZONE_HAND,
      sequence: 1,
    );
    stage.update(
      board: board0,
      chain: const DuelChainState(chains: [link]),
    );
    final board1 = board0.copyWith(
      selfHand: [111],
      selfGrave: 1,
      selfGraveCodes: [222],
    );
    stage.update(
      board: board1,
      chain: const DuelChainState(chains: [link]),
    );
    expect(stage.displayBoard.selfHand, [111, 222]);

    // 对手的效果把这一环的效果无效了（卡片尚未轮到结算）。
    const failedLink = ChainLink(
      code: 222,
      controller: 0,
      zone: CARD_ZONE_HAND,
      sequence: 1,
      disabled: true,
    );
    final u = stage.update(
      board: board1,
      chain: const DuelChainState(chains: [failedLink]),
    );
    expect(u.failureChanged, isTrue);
    final maps = stage.failureMaps(0);
    expect(maps.selfHand[1], ChainFailure.disabled);
    // 失败确定后下一帧立即放行，不再原地停留 0.9s。
    stage.tick(0.02);
    expect(stage.displayBoard.selfHand, [111]);
    // 放行后原下标的 sticky 失败标记立即清掉：手牌会左移，留着会错贴到
    // 下一张卡上；场上卡也在放行时清理源槽位标记。
    expect(stage.failureMaps(0).selfHand, isEmpty);
    stage.tick(ChainDepartureStage.failureHoldSeconds);
    expect(stage.failureMaps(0).selfHand, isEmpty);
  });

  test('场上代价卡（非链环素材）：结算开始后放行；环卡等该环结算完成', () {
    final stage = ChainDepartureStage();
    const cardA = FieldCard(
      code: 10,
      controller: 0,
      zone: CARD_ZONE_MZONE,
      sequence: 0,
    );
    const cardB = FieldCard(
      code: 11,
      controller: 0,
      zone: CARD_ZONE_MZONE,
      sequence: 1,
    );
    const board0 = DuelBoardState(
      myController: 0,
      fieldCards: {'0_4_0': cardA, '0_4_1': cardB},
    );
    stage.update(board: board0, chain: const DuelChainState());
    const link = ChainLink(
      code: 10,
      controller: 0,
      zone: CARD_ZONE_MZONE,
      sequence: 0,
    );
    stage.update(
      board: board0,
      chain: const DuelChainState(chains: [link]),
    );
    final move = _move(
      id: 2,
      code: 11,
      fromLocation: CARD_ZONE_MZONE,
      toLocation: CARD_ZONE_GRAVE,
      fromSeq: 1,
    );
    final board1 = board0.copyWith(
      fieldCards: const {},
      selfGrave: 2,
      selfGraveCodes: [10, 11],
      cardMoveTick: 2,
      cardMoveEvent: move,
    );
    stage.update(
      board: board1,
      chain: const DuelChainState(chains: [link]),
    );
    expect(stage.displayBoard.fieldCards.keys, containsAll(['0_4_0', '0_4_1']));
    expect(stage.displayBoard.selfGrave, 0);
    expect(stage.takeDeferredMoveEvent(move), isTrue);

    // 进入结算：非环素材（11）开始倒计时放行；环卡（10）还压着。
    stage.update(
      board: board1,
      chain: const DuelChainState(chains: [link], chainSealed: true),
    );
    stage.tick(ChainDepartureStage.costLinger + 0.05);
    expect(stage.displayBoard.fieldCards.keys, ['0_4_0']);
    expect(stage.displayBoard.selfGrave, 1);
    expect(stage.takeReleasedMoves().map((e) => e.id), [2]);

    // 环卡结算完成才放行。
    stage.update(
      board: board1,
      chain: const DuelChainState(
        chains: [
          ChainLink(
            code: 10,
            controller: 0,
            zone: CARD_ZONE_MZONE,
            sequence: 0,
            solved: true,
          ),
        ],
        chainSealed: true,
      ),
    );
    stage.tick(0.02);
    expect(stage.displayBoard.fieldCards, isEmpty);
    expect(stage.displayBoard.selfGrave, 2);
  });

  test('结算成功的连锁卡在 CHAIN_END 后才移出：仍带连锁序号放行', () {
    final stage = ChainDepartureStage();
    const card = FieldCard(
      code: 10,
      controller: 0,
      zone: CARD_ZONE_SZONE,
      sequence: 0,
    );
    const board0 = DuelBoardState(myController: 0, fieldCards: {'0_8_0': card});
    const link = ChainLink(
      code: 10,
      controller: 0,
      zone: CARD_ZONE_SZONE,
      sequence: 0,
    );
    stage.update(board: board0, chain: const DuelChainState());
    stage.update(
      board: board0,
      chain: const DuelChainState(chains: [link], chainSealed: true),
    );
    stage.update(
      board: board0,
      chain: DuelChainState(
        chains: [link.copyWith(solved: true)],
        chainSealed: true,
      ),
    );
    stage.update(board: board0, chain: const DuelChainState());
    final move = _move(
      id: 1,
      code: 10,
      fromLocation: CARD_ZONE_SZONE,
      toLocation: CARD_ZONE_GRAVE,
    );
    final moved = board0.copyWith(
      fieldCards: const {},
      selfGrave: 1,
      selfGraveCodes: const [10],
      cardMoveTick: 1,
      cardMoveEvent: move,
    );
    stage.update(board: moved, chain: const DuelChainState());
    expect(stage.takeDeferredMoveEvent(move), isTrue);
    stage.tick(0.02);
    expect(stage.takeReleasedMoves().single.id, 1);
    final mark = stage.takeReleasedMark(1);
    expect(mark?.failure, isNull);
    expect(mark?.sequence, 1);
  });

  test('结算阶段发生的离场（效果处理送墓）不被暂存，按权威状态即时出', () {
    final stage = ChainDepartureStage();
    const card = FieldCard(
      code: 10,
      controller: 0,
      zone: CARD_ZONE_SZONE,
      sequence: 0,
    );
    const board0 = DuelBoardState(myController: 0, fieldCards: {'0_8_0': card});
    const link = ChainLink(
      code: 10,
      controller: 0,
      zone: CARD_ZONE_SZONE,
      sequence: 0,
    );
    stage.update(board: board0, chain: const DuelChainState());
    stage.update(
      board: board0,
      chain: const DuelChainState(chains: [link], chainSealed: true),
    );
    final board1 = const DuelBoardState(
      myController: 0,
      fieldCards: {},
      selfGrave: 1,
      selfGraveCodes: [10],
    );
    stage.update(
      board: board1,
      chain: const DuelChainState(chains: [link], chainSealed: true),
    );
    expect(stage.displayBoard.fieldCards, isEmpty);
    expect(stage.displayBoard.selfGrave, 1);
  });

  test('本轮连锁中新登场的卡马上被送墓（如召唤被无效）：等连锁结束再离场', () {
    final stage = ChainDepartureStage();
    const board0 = DuelBoardState(myController: 0);
    stage.update(board: board0, chain: const DuelChainState());
    const trapLink = ChainLink(
      code: 99,
      controller: 1,
      zone: CARD_ZONE_SZONE,
      sequence: 0,
    );
    stage.update(
      board: board0,
      chain: const DuelChainState(chains: [trapLink]),
    );
    const monster = FieldCard(
      code: 77,
      controller: 0,
      zone: CARD_ZONE_MZONE,
      sequence: 0,
    );
    const boardA = DuelBoardState(
      myController: 0,
      fieldCards: {'0_4_0': monster},
    );
    stage.update(
      board: boardA,
      chain: const DuelChainState(chains: [trapLink]),
    );
    expect(stage.displayBoard.fieldCards.containsKey('0_4_0'), isTrue);

    final move = _move(
      id: 9,
      code: 77,
      fromLocation: CARD_ZONE_MZONE,
      toLocation: CARD_ZONE_GRAVE,
    );
    final boardB = const DuelBoardState(myController: 0).copyWith(
      fieldCards: const {},
      selfGrave: 1,
      selfGraveCodes: [77],
      cardMoveTick: 1,
      cardMoveEvent: move,
    );
    // 进入结算后：召唤被无效 → 怪兽在结算期消失。先压住，不立刻送墓。
    stage.update(
      board: boardB,
      chain: const DuelChainState(chains: [trapLink], chainSealed: true),
    );
    expect(stage.displayBoard.fieldCards.containsKey('0_4_0'), isTrue);
    expect(stage.displayBoard.selfGrave, 0);
    expect(stage.takeDeferredMoveEvent(move), isTrue);
    stage.tick(1.0);
    expect(stage.displayBoard.fieldCards.containsKey('0_4_0'), isTrue);

    // 连锁结束才放行，补播离场。
    stage.update(board: boardB, chain: const DuelChainState());
    stage.tick(ChainDepartureStage.endLinger + 0.05);
    expect(stage.displayBoard.fieldCards, isEmpty);
    expect(stage.displayBoard.selfGrave, 1);
    expect(stage.takeReleasedMoves().map((e) => e.id), [9]);
  });

  test('对方手牌隐藏（全 0 占位）被效果无效：按链环下标暂存，BAN 挂在真正发动的卡上', () {
    final stage = ChainDepartureStage();
    const board0 = DuelBoardState(
      myController: 0,
      selfHand: [1, 2],
      opponentHand: [0, 0, 0, 0, 0],
    );
    stage.update(board: board0, chain: const DuelChainState());
    // 对方在下标 1 发动 23434538（对方手牌只有 0 占位，值上分不出是哪张）。
    const oppLink = ChainLink(
      code: 23434538,
      controller: 1,
      zone: CARD_ZONE_HAND,
      sequence: 1,
    );
    stage.update(
      board: board0,
      chain: const DuelChainState(chains: [oppLink]),
    );
    final move = _move(
      id: 21,
      code: 23434538,
      fromLocation: CARD_ZONE_HAND,
      toLocation: CARD_ZONE_GRAVE,
      fromSeq: 1,
      controller: 1,
    );
    final board1 = board0.copyWith(
      opponentHand: [0, 0, 0, 0],
      oppGrave: 1,
      opponentGraveCodes: [23434538],
      cardMoveTick: 1,
      cardMoveEvent: move,
    );
    stage.update(
      board: board1,
      chain: const DuelChainState(chains: [oppLink]),
    );
    expect(stage.displayBoard.opponentHand.length, 5);
    expect(stage.displayBoard.oppGrave, 0);
    expect(stage.takeDeferredMoveEvent(move), isTrue);

    // 结算阶段：效果被无效 → 下标 1 的卡挂上 BAN 标记。
    const failedLink = ChainLink(
      code: 23434538,
      controller: 1,
      zone: CARD_ZONE_HAND,
      sequence: 1,
      disabled: true,
    );
    stage.update(
      board: board1,
      chain: const DuelChainState(chains: [failedLink], chainSealed: true),
    );
    expect(stage.failureMaps(0).oppHand[1], ChainFailure.disabled);
    expect(stage.displayBoard.opponentHand.length, 5);

    // 下一帧立即带着 BAN 飞走，旧下标的 sticky 标记同步清掉（不会错贴到下一张）。
    stage.tick(0.02);
    expect(stage.displayBoard.opponentHand, [0, 0, 0, 0]);
    expect(stage.failureMaps(0).oppHand, isEmpty);
    expect(stage.takeReleasedMoves().map((e) => e.id), [21]);
    final mark = stage.takeReleasedMark(21);
    expect(mark?.failure, ChainFailure.disabled);
    expect(mark?.sequence, 1);
    expect(stage.failureMaps(0).oppHand, isEmpty);
  });

  for (final zone in [CARD_ZONE_MZONE, CARD_ZONE_SZONE, CARD_ZONE_FZONE]) {
    test('结算期 $zone 发动无效后移出，下一帧带着 BAN 起飞且 CHAIN_END 不截断', () {
      final stage = ChainDepartureStage();
      final z = zone == CARD_ZONE_FZONE ? CARD_ZONE_SZONE : zone;
      final seq = zone == CARD_ZONE_FZONE ? 5 : 0;
      final key = '0_${z}_$seq';
      final board = DuelBoardState(
        fieldCards: {
          key: FieldCard(code: 10, controller: 0, zone: z, sequence: seq),
        },
      );
      final failed = DuelChainState(
        chainSealed: true,
        chains: [
          ChainLink(
            controller: 0,
            zone: zone,
            sequence: 0,
            code: 10,
            negated: true,
          ),
        ],
      );
      stage.update(board: board, chain: const DuelChainState());
      stage.update(board: board, chain: failed);
      final move = _move(
        id: 1,
        code: 10,
        fromLocation: z,
        fromSeq: seq,
        toLocation: CARD_ZONE_GRAVE,
      );
      final moved = board.copyWith(
        cardMoveTick: 1,
        cardMoveEvent: move,
        fieldCards: const {},
        selfGrave: 1,
        selfGraveCodes: [10],
      );
      stage.update(board: moved, chain: failed);
      stage.update(board: moved, chain: const DuelChainState());
      expect(stage.failureMaps(0).field[key], ChainFailure.negated);
      stage.tick(.02);
      expect(stage.displayBoard, same(moved));
      expect(stage.displayChains, isEmpty);
      expect(stage.failureMaps(0).field, isEmpty);
      expect(stage.takeReleasedMoves().single.id, 1);
      final mark = stage.takeReleasedMark(1);
      expect(mark?.failure, ChainFailure.negated);
      expect(mark?.sequence, 1);
      expect(stage.releasedFieldMarkFor(key)?.failure, ChainFailure.negated);
      expect(stage.releasedFieldMarkFor(key)?.sequence, 1);
    });
  }

  for (final zone in [CARD_ZONE_GRAVE, CARD_ZONE_REMOVED]) {
    test('卡堆（$zone）：先移出再报无效，下一帧带着 BAN 放行并清除角标', () {
      final stage = ChainDepartureStage();
      final key = zone == CARD_ZONE_GRAVE ? 'self_grave' : 'self_removed';
      final board = DuelBoardState(
        cardMoveTick: 1,
        selfGrave: zone == CARD_ZONE_GRAVE ? 1 : 0,
        selfGraveCodes: zone == CARD_ZONE_GRAVE ? const [10] : const [],
        selfRemoved: zone == CARD_ZONE_REMOVED ? 1 : 0,
        selfRemovedCodes: zone == CARD_ZONE_REMOVED ? const [10] : const [],
      );
      final pileLink = ChainLink(
        code: 10,
        controller: 0,
        zone: zone,
        sequence: 0,
      );
      stage.update(board: board, chain: const DuelChainState());
      stage.update(
        board: board,
        chain: DuelChainState(chains: [pileLink]),
      );
      // 先移出卡堆（如「无效并除外」），再收到效果被无效。
      final move = _move(
        id: 1,
        code: 10,
        fromLocation: zone,
        toLocation: CARD_ZONE_MZONE,
        toSeq: 1,
      );
      final moved = board.copyWith(
        selfGrave: 0,
        selfGraveCodes: const [],
        selfRemoved: 0,
        selfRemovedCodes: const [],
        fieldCards: const {
          '0_4_1': FieldCard(
            code: 10,
            controller: 0,
            zone: CARD_ZONE_MZONE,
            sequence: 1,
          ),
        },
        cardMoveTick: 2,
        cardMoveEvent: move,
      );
      stage.update(
        board: moved,
        chain: DuelChainState(chains: [pileLink]),
      );
      expect(stage.failureMaps(0).field, isEmpty);
      final failed = DuelChainState(
        chains: [pileLink.copyWith(disabled: true)],
      );
      stage.update(board: moved, chain: failed);
      expect(stage.failureMaps(0).field[key], ChainFailure.disabled);
      expect(stage.takeDeferredMoveEvent(move), isTrue);
      stage.tick(.02);
      expect(stage.takeReleasedMoves().single.id, move.id);
      final mark = stage.takeReleasedMark(move.id);
      expect(mark?.failure, ChainFailure.disabled);
      expect(mark?.sequence, 1);
      expect(stage.displayBoard, same(moved));
      expect(stage.failureMaps(0).field, isEmpty);
      stage.update(board: moved, chain: failed);
      expect(stage.displayChains.single, isNull);
      expect(stage.failureMaps(0).field, isEmpty);
    });
  }
}
