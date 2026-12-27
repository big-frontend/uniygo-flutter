/// CardMoveEvent 生成矩阵测试（applyMove → 飞牌事件）。
///
/// 断言矩阵：各方向移动生成事件 / 涉及对方手牌隐私 code=0 /
/// 抽卡（卡组→手牌）不生成（走 drawAnimationEvent 管线）/ tick 单调。
library;

///
/// 拆分后：飞牌事件与场地事实归 board（duelBoardProvider），
/// 抽卡动画事件与场地事实都归 board（duelBoardProvider）。MSG_MOVE 是复合消息，
/// 统一按 router 的分发顺序：先落 board 事实、再按 board
/// 返回的展示方补抽卡动画），测试因此直接经编排层驱动。

import 'dart:async';
import 'dart:typed_data';

import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/duel/states/duel_board_state.dart';
import 'package:biz/duel/field/duel_status_provider.dart';
import 'package:biz/service_providers.dart';
import 'package:biz/ygo_data_service.dart';
import 'package:biz/ygo_sound_service.dart';
import 'package:duelink/duelink.dart' hide CardInfo;
import 'package:duelink/duelink.dart' as dl show CardInfo;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:resource_data/ygo_data.dart';

class _StubCardService extends ICardService {
  @override
  dynamic envType;
  @override
  Future<CardInfo?> getCard(int code) async => null;
  @override
  Future<Uint8List> getCardImage(int code) => throw UnimplementedError();
  @override
  String getCardImageUrl(int code) => '';
  @override
  Future<List<CardInfo>> searchCards(String keyword) async => const [];
  @override
  Future<List<CardInfo>> searchCombined({
    String? query,
    int? cardType,
    int? attribute,
    int? race,
    int maxResults = 100,
  }) async => const [];
}

class _StubDeckService extends IDeckService {
  @override
  Future<List<DeckInfo>> loadDeckList() async => const [];
}

class _StubBanlistService extends IBanlistService {
  @override
  LfTable? getLfTable(int hash) => null;
}

class _FakeDuelService implements IDuelService {
  @override
  Stream<RoomStage> get onRoomStageChange => const Stream.empty();
  @override
  Stream<YgoStocMsg> get onServerMessage => const Stream.empty();
  @override
  Stream<YgoStocMsg> get onChatServerMessage => const Stream.empty();
  @override
  Stream<DuelPhase> get onDuelPhaseMessage => const Stream.empty();
  @override
  ConnectionState get connectionState => ConnectionConnected();
  @override
  Future<void> connect(Uri address) async {}
  @override
  Future<void> disconnect() async {}
  @override
  void setPlayerName(String name) {}
  @override
  void enterRoom(String password) {}
  @override
  void submitDeck(
    Uint8List mainDeck,
    Uint8List extraDeck, [
    Uint8List? sideDeck,
  ]) {}
  @override
  void ready() {}
  @override
  void unready() {}
  @override
  void startDuel() {}
  @override
  void kickPlayer(int pos) {}
  @override
  void becomeObserver() {}
  @override
  void becomeDuelist() {}
  @override
  void chooseHand(HandType hand) {}
  @override
  void chooseTurnOrder(bool goFirst) {}
  @override
  void playGameResponse(CtosGameMsgResponse response) {}
  @override
  void surrender() {}
  @override
  void confirmTime() {}
  @override
  void sendChat(String message) {}
}

CardLocation loc(int controller, int location, int sequence) => CardLocation(
  controller: controller,
  location: location,
  sequence: sequence,
  position: 0x1,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProviderContainer container;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    container = ProviderContainer(
      overrides: [
        duelServiceProvider.overrideWithValue(_FakeDuelService()),
        dataServiceProvider.overrideWithValue(
          YgoDataService(
            cardService: _StubCardService(),
            deckService: _StubDeckService(),
            banlistService: _StubBanlistService(),
          ),
        ),
        ygoSoundServiceProvider.overrideWithValue(YgoSoundService()),
      ],
    );
    // 锚定己方 controller=0：MSG_START 的 board 段（复合消息由 router 编排）。
    container
        .read(duelBoardProvider.notifier)
        .applyStart(
          const MsgStart(
            playerType: 0,
            life1: 8000,
            life2: 8000,
            deckSize1: 40,
            extraSize1: 15,
            deckSize2: 40,
            extraSize2: 15,
          ),
        );
  });
  tearDown(() => container.dispose());

  DuelBoardState board() => container.read(duelBoardProvider);
  DuelBoardState effect() => container.read(duelBoardProvider);

  /// MSG_MOVE 的两段（与 router 的分发顺序一致）：board 合成场地事实并
  /// 返回抽卡展示方，非空时再补 board 的抽卡动画事件。
  void move(int code, CardLocation from, CardLocation to, {int reason = 0}) {
    final drawPlayer = container
        .read(duelBoardProvider.notifier)
        .applyMove(MsgMove(code: code, from: from, to: to, reason: reason));
    if (drawPlayer == null) return;
    container
        .read(duelBoardProvider.notifier)
        .emitDrawAnimation(
          player: drawPlayer,
          codes: const [0],
          turnCount: container.read(duelStatusProvider).turnCount,
        );
  }

  group('CardMoveEvent 生成矩阵', () {
    test('手牌→墓地：生成事件，code 保留', () {
      move(89631139, loc(0, CARD_ZONE_HAND, 0), loc(0, CARD_ZONE_GRAVE, 0));
      final e = board().cardMoveEvent;
      expect(e, isNotNull);
      expect(e!.code, 89631139);
      expect(e.fromLocation, CARD_ZONE_HAND);
      expect(e.toLocation, CARD_ZONE_GRAVE);
      expect(board().cardMoveTick, e.id);
    });

    test('墓地→手牌 / 场上→墓地 / 墓地→场上 / 场上→手牌：都生成', () {
      move(100, loc(0, CARD_ZONE_GRAVE, 0), loc(0, CARD_ZONE_HAND, 0));
      expect(board().cardMoveEvent!.toLocation, CARD_ZONE_HAND);
      move(200, loc(0, CARD_ZONE_MZONE, 0), loc(0, CARD_ZONE_GRAVE, 0));
      expect(board().cardMoveEvent!.fromLocation, CARD_ZONE_MZONE);
      move(300, loc(0, CARD_ZONE_GRAVE, 1), loc(0, CARD_ZONE_MZONE, 2));
      expect(board().cardMoveEvent!.toLocation, CARD_ZONE_MZONE);
      move(400, loc(0, CARD_ZONE_MZONE, 1), loc(0, CARD_ZONE_HAND, 0));
      expect(board().cardMoveEvent!.toLocation, CARD_ZONE_HAND);
    });

    test('涉及对方手牌：code 置 0（隐私）', () {
      // 对方手牌 → 对方墓地
      move(89631139, loc(1, CARD_ZONE_HAND, 0), loc(1, CARD_ZONE_GRAVE, 0));
      expect(board().cardMoveEvent!.code, 0);
      // 对方墓地 → 对方手牌
      move(89631139, loc(1, CARD_ZONE_GRAVE, 0), loc(1, CARD_ZONE_HAND, 0));
      expect(board().cardMoveEvent!.code, 0);
    });

    test('对方区域间移动（不涉及手牌）：code 保留', () {
      move(89631139, loc(1, CARD_ZONE_MZONE, 0), loc(1, CARD_ZONE_GRAVE, 0));
      expect(board().cardMoveEvent!.code, 89631139);
    });

    test('抽卡（卡组→手牌）不生成 CardMoveEvent', () {
      // 己方抽卡
      move(89631139, loc(0, CARD_ZONE_DECK, 0), loc(0, CARD_ZONE_HAND, 0));
      expect(board().cardMoveEvent, isNull);
      // 对方抽卡：走既有 drawAnimationEvent 管线
      move(0, loc(1, CARD_ZONE_DECK, 0), loc(1, CARD_ZONE_HAND, 0));
      expect(board().cardMoveEvent, isNull);
      expect(effect().drawAnimationEvent, isNotNull);
    });

    test('reason 透传到 CardMoveEvent，可区分效果破坏与普通移动', () {
      move(
        46986414,
        loc(0, CARD_ZONE_MZONE, 0),
        loc(0, CARD_ZONE_GRAVE, 0),
        reason: 65,
      );
      final destroyed = board().cardMoveEvent!;
      expect(destroyed.reason, 65);
      expect(destroyed.isDestroyed, isTrue);
      expect(destroyed.isEffectDestroyed, isTrue);
      expect(destroyed.isBattleDestroyed, isFalse);

      move(46986414, loc(0, CARD_ZONE_MZONE, 1), loc(0, CARD_ZONE_GRAVE, 0));
      final normal = board().cardMoveEvent!;
      expect(normal.reason, 0);
      expect(normal.isDestroyed, isFalse);
    });

    test('tick 单调递增', () {
      move(1, loc(0, CARD_ZONE_MZONE, 0), loc(0, CARD_ZONE_GRAVE, 0));
      move(2, loc(0, CARD_ZONE_MZONE, 1), loc(0, CARD_ZONE_GRAVE, 1));
      move(3, loc(0, CARD_ZONE_GRAVE, 0), loc(0, CARD_ZONE_REMOVED, 0));
      expect(board().cardMoveTick, 3);
      expect(board().cardMoveEvent!.id, 3);
    });

    test('msg.code<=0 时从 from 位置字段卡补充卡码', () {
      // 先放一张字段卡（经 MSG_MOVE 上场无法直接构造，用 copyWith 快照）
      // —— 里侧怪被送墓时 MSG_MOVE 的 code 为 0，但场上已知卡码。
      // 这里通过先一次带码 move 上场（hand→mzone）建立字段卡，
      // 再一次 code=0 的 move 送墓验证补充逻辑。
      move(46986414, loc(0, CARD_ZONE_HAND, 0), loc(0, CARD_ZONE_MZONE, 0));
      move(0, loc(0, CARD_ZONE_MZONE, 0), loc(0, CARD_ZONE_GRAVE, 0));
      expect(board().cardMoveEvent!.code, 46986414);
    });

    test('msg.code<=0 时从己方手牌补可见卡码', () {
      final notifier = container.read(duelBoardProvider.notifier);
      notifier.applyDraw(const MsgDraw(player: 0, count: 2, cards: [111, 222]));
      move(0, loc(0, CARD_ZONE_HAND, 1), loc(0, CARD_ZONE_MZONE, 0));
      expect(board().cardMoveEvent!.code, 222);
    });

    test('MSG_CONFIRM_CARDS 只替换一个占位码，不缩短抽牌事件张数', () {
      final notifier = container.read(duelBoardProvider.notifier);
      notifier.applyDraw(const MsgDraw(player: 1, count: 2, cards: [111, 222]));
      notifier.emitDrawAnimation(player: 1, codes: const [0, 0], turnCount: 1);
      notifier.revealDeckToHandDraw(const [
        dl.CardInfo(
          code: 111,
          controller: 1,
          location: CARD_ZONE_HAND,
          sequence: 0,
        ),
      ]);
      final event = board().drawAnimationEvent!;
      expect(event.codes, [111, 0]);
      expect(event.revealCard, isTrue);
    });

    test('applyMove 只发一次通知（表现层同帧拿到离场去向）', () {
      // 回归：曾经拆成「删旧位置 → 写新位置 → 写 cardMoveEvent」三次
      // state= 赋值，第一条通知到达时事件还没生成，3D 立牌只能落到
      // 「原地倒地」兜底，送墓/回卡组/回额外三条轨迹全部丢失。
      move(1000, loc(0, CARD_ZONE_HAND, 1), loc(0, CARD_ZONE_MZONE, 0));
      var notifications = 0;
      final sub = container.listen(
        duelBoardProvider,
        (prev, next) => notifications++,
      );
      move(1000, loc(0, CARD_ZONE_MZONE, 0), loc(0, CARD_ZONE_GRAVE, 0));
      expect(notifications, 1);
      sub.close();
    });
  });

  group('对象 / 装备关系反馈状态', () {
    setUp(() {
      move(100, loc(0, CARD_ZONE_HAND, 0), loc(0, CARD_ZONE_MZONE, 0));
      move(200, loc(1, CARD_ZONE_HAND, 0), loc(1, CARD_ZONE_MZONE, 1));
      move(300, loc(0, CARD_ZONE_HAND, 1), loc(0, CARD_ZONE_SZONE, 0));
    });

    test('BECOME_TARGET 写入目标集合并产生事件 tick', () {
      final notifier = container.read(duelBoardProvider.notifier);
      notifier.applyBecomeTarget(
        const MsgBecomeTarget(
          count: 1,
          locations: [
            CardLocation(
              controller: 1,
              location: CARD_ZONE_MZONE,
              sequence: 1,
              position: 0,
            ),
          ],
        ),
      );
      final state = board();
      expect(state.effectTargetKeys, contains('1_4_1'));
      expect(state.relationEvent?.type, DuelRelationEventType.becomeTarget);
      expect(state.relationEvent?.targetKeys, ['1_4_1']);
      expect(state.relationTick, 1);
    });

    test('CARD_TARGET 建立带来源的取对象关系并标记目标', () {
      final notifier = container.read(duelBoardProvider.notifier);
      notifier.applyCardTarget(
        const MsgCardTarget(
          source: CardLocation(
            controller: 0,
            location: CARD_ZONE_MZONE,
            sequence: 0,
            position: 0,
          ),
          target: CardLocation(
            controller: 1,
            location: CARD_ZONE_MZONE,
            sequence: 1,
            position: 0,
          ),
        ),
      );
      final state = board();
      expect(
        state.cardLinks,
        contains(
          const DuelCardLink(
            kind: DuelCardLinkKind.cardTarget,
            sourceKey: '0_4_0',
            targetKey: '1_4_1',
          ),
        ),
      );
      expect(state.effectTargetKeys, contains('1_4_1'));
      expect(state.relationEvent?.sourceKey, '0_4_0');
      expect(state.relationEvent?.type, DuelRelationEventType.cardTarget);
    });

    test('EQUIP 和 CANCEL_TARGET 更新关系集合', () {
      final notifier = container.read(duelBoardProvider.notifier);
      notifier.applyEquip(
        const MsgEquip(
          source: CardLocation(
            controller: 0,
            location: CARD_ZONE_SZONE,
            sequence: 0,
            position: 0,
          ),
          target: CardLocation(
            controller: 0,
            location: CARD_ZONE_MZONE,
            sequence: 0,
            position: 0,
          ),
        ),
      );
      expect(
        board().cardLinks,
        contains(
          const DuelCardLink(
            kind: DuelCardLinkKind.equip,
            sourceKey: '0_8_0',
            targetKey: '0_4_0',
          ),
        ),
      );
      expect(board().relationEvent?.type, DuelRelationEventType.equip);

      notifier.applyCardTarget(
        const MsgCardTarget(
          source: CardLocation(
            controller: 0,
            location: CARD_ZONE_MZONE,
            sequence: 0,
            position: 0,
          ),
          target: CardLocation(
            controller: 1,
            location: CARD_ZONE_MZONE,
            sequence: 1,
            position: 0,
          ),
        ),
      );
      notifier.applyCancelTarget(
        const MsgCancelTarget(
          source: CardLocation(
            controller: 0,
            location: CARD_ZONE_MZONE,
            sequence: 0,
            position: 0,
          ),
          target: CardLocation(
            controller: 1,
            location: CARD_ZONE_MZONE,
            sequence: 1,
            position: 0,
          ),
        ),
      );
      expect(
        board().cardLinks.any(
          (link) =>
              link.kind == DuelCardLinkKind.cardTarget &&
              link.sourceKey == '0_4_0',
        ),
        isFalse,
      );
      expect(board().relationEvent?.type, DuelRelationEventType.cancelTarget);
    });

    test('卡片离场后自动清理失效的目标和连线', () {
      final notifier = container.read(duelBoardProvider.notifier);
      notifier.applyBecomeTarget(
        const MsgBecomeTarget(
          count: 1,
          locations: [
            CardLocation(
              controller: 1,
              location: CARD_ZONE_MZONE,
              sequence: 1,
              position: 0,
            ),
          ],
        ),
      );
      notifier.applyCardTarget(
        const MsgCardTarget(
          source: CardLocation(
            controller: 0,
            location: CARD_ZONE_MZONE,
            sequence: 0,
            position: 0,
          ),
          target: CardLocation(
            controller: 1,
            location: CARD_ZONE_MZONE,
            sequence: 1,
            position: 0,
          ),
        ),
      );
      move(200, loc(1, CARD_ZONE_MZONE, 1), loc(1, CARD_ZONE_GRAVE, 0));
      expect(board().effectTargetKeys, isNot(contains('1_4_1')));
      expect(
        board().cardLinks.any((link) => link.targetKey == '1_4_1'),
        isFalse,
      );
    });
  });

  group('叠放素材移动（isOverlay）不污染目的地区域', () {
    test('超量素材叠放到额外卡组的宿主：不写进额外卡组列表、不发射送额外事件', () {
      final n = container.read(duelBoardProvider.notifier);
      n.applyMove(
        MsgMove(
          code: 52277807,
          from: loc(1, CARD_ZONE_HAND, 0),
          to: loc(1, CARD_ZONE_MZONE, 1),
          reason: 0,
        ),
      );
      expect(board().fieldCards['1_4_1']?.code, 52277807);
      final tickBefore = board().cardMoveTick;

      n.applyMove(
        const MsgMove(
          code: 52277807,
          from: CardLocation(
            controller: 1,
            location: CARD_ZONE_MZONE,
            sequence: 1,
          ),
          to: CardLocation(
            controller: 1,
            location: CARD_ZONE_EXTRA,
            sequence: 11,
            isOverlay: true,
            overlaySequence: 0,
          ),
          reason: 2097160,
        ),
      );
      // 素材离开场上，但绝不是「送进额外卡组」。
      expect(board().fieldCards.containsKey('1_4_1'), isFalse);
      expect(board().opponentExtraCodes, isNot(contains(52277807)));
      expect(board().oppExtra, 15, reason: '额外卡组张数不应被素材撑大');
      expect(board().cardMoveTick, tickBefore, reason: '叠放到额外宿主不生成飞牌事件');
    });

    test('叠放到场上宿主：只增宿主素材数，不覆盖宿主卡面；取下时只减素材数并进墓地', () {
      final n = container.read(duelBoardProvider.notifier);
      n.applyMove(
        MsgMove(
          code: 58069384,
          from: loc(1, CARD_ZONE_HAND, 0),
          to: loc(1, CARD_ZONE_MZONE, 2),
          reason: 0,
        ),
      );
      n.applyMove(
        MsgMove(
          code: 999,
          from: loc(1, CARD_ZONE_HAND, 0),
          to: loc(1, CARD_ZONE_MZONE, 3),
          reason: 0,
        ),
      );
      n.applyMove(
        const MsgMove(
          code: 999,
          from: CardLocation(
            controller: 1,
            location: CARD_ZONE_MZONE,
            sequence: 3,
          ),
          to: CardLocation(
            controller: 1,
            location: CARD_ZONE_MZONE,
            sequence: 2,
            isOverlay: true,
            overlaySequence: 0,
          ),
          reason: 2097160,
        ),
      );
      expect(board().fieldCards.containsKey('1_4_3'), isFalse);
      expect(board().fieldCards['1_4_2']?.code, 58069384);
      expect(board().fieldCards['1_4_2']?.overlayCount, 1);
      expect(board().opponentExtraCodes, isEmpty);
      expect(board().oppGrave, 0);

      n.applyMove(
        const MsgMove(
          code: 999,
          from: CardLocation(
            controller: 1,
            location: CARD_ZONE_MZONE,
            sequence: 2,
            isOverlay: true,
            overlaySequence: 0,
          ),
          to: CardLocation(
            controller: 1,
            location: CARD_ZONE_GRAVE,
            sequence: 0,
            position: POS_FACEUP_ATTACK,
          ),
          reason: 64,
        ),
      );
      // 取下素材不删宿主，宿主素材数减一，素材进墓地。
      expect(board().fieldCards['1_4_2']?.code, 58069384);
      expect(board().fieldCards['1_4_2']?.overlayCount, 0);
      expect(board().opponentGraveCodes, contains(999));
      expect(board().oppGrave, 1);
    });

    test('确认展示带 OVERLAY 位的卡：不按宿主 location 写进额外列表', () {
      final n = container.read(duelBoardProvider.notifier);
      n.syncConfirmedCard(
        const dl.CardInfo(
          code: 52277807,
          controller: 1,
          location: CARD_ZONE_EXTRA | LOCATION_OVERLAY,
          sequence: 11,
        ),
      );
      expect(board().opponentExtraCodes, isNot(contains(52277807)));
      expect(board().oppExtra, 15, reason: '额外卡组张数不应被素材撑大');
    });
  });
}
