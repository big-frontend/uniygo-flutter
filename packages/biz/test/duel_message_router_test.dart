/// 对局消息节奏泵在 DuelMessageRouter 的接线测试。
///
/// 背景：竞技观战中途加入时服务器一次性推送开局以来的全部消息，
/// 收到即分发导致 UI 瞬间刷新几百次。router 现经 MessagePump 按自适应
/// 节奏消费：空闲直通、爆发降档、MSG_START 清队、TIME_LIMIT 绕过队列，
/// MSG_NEW_PHASE 并入队列与画面同源同节奏（不再走 onDuelPhaseMessage
/// 独立流）。
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/duel/states/duel_board_state.dart';
import 'package:biz/duel/field/duel_chain_provider.dart';
import 'package:biz/duel/states/duel_chain_state.dart';
import 'package:biz/duel/field/duel_status_provider.dart';
import 'package:biz/duel/field/duel_lp_provider.dart';
import 'package:biz/duel/states/duel_status_state.dart';
import 'package:biz/duel/field/card_confirm_provider.dart';
import 'package:biz/duel/states/card_confirm_state.dart';
import 'package:biz/duel/field/duel_log_provider.dart';
import 'package:biz/duel/states/duel_log_state.dart';
import 'package:biz/duel/field/duel_message_router.dart';
import 'package:biz/duel/states/random_event_state.dart';
import 'package:biz/duel/field/random_event_provider.dart';
import 'package:biz/duel/field/select_provider.dart';
import 'package:biz/duel/states/chain_response_mode.dart';
import 'package:biz/service_providers.dart';
import 'package:biz/ygo_data_service.dart';
import 'package:biz/ygo_sound_service.dart';
import 'package:biz/replay/duel_recording_store.dart';
import 'package:duelink/duelink.dart' hide CardInfo;
import 'package:duelink/duelink.dart' as dl show CardInfo;
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resource_data/ygo_data.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:resource_storage/ygo_storage.dart';
import 'package:biz/duel/states/select/select_prompt.dart';

// ── 桩（对齐 field_start_lp_test） ──

/// 测试用卡信息表：需要卡名/卡种（永续魔陷判定）的用例往这里塞数据。
final Map<int, CardInfo> _testCards = {};

class _StubCardService extends ICardService {
  @override
  dynamic envType;
  @override
  Future<CardInfo?> getCard(int code) async => _testCards[code];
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

/// 同步广播消息流的假决斗服务：emit 即送达 listener（无事件循环跳跃），
/// 便于在 fakeAsync 里精确控制入队时序。
class _FakeDuelService implements IDuelService {
  final _msgController = StreamController<YgoStocMsg>.broadcast(sync: true);

  /// 最近一次回包（RPS/RETRY 测试用）。
  CtosGameMsgResponse? lastResponse;

  void emit(YgoStocMsg msg) => _msgController.add(msg);

  @override
  Stream<YgoStocMsg> get onServerMessage => _msgController.stream;
  @override
  Stream<RoomStage> get onRoomStageChange => const Stream.empty();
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
  void playGameResponse(CtosGameMsgResponse response) {
    lastResponse = response;
  }

  @override
  void surrender() {}
  @override
  void confirmTime() {}
  @override
  void sendChat(String message) {}
}

/// 开启「跳到当前局面」的设置桩。
class _JumpSettingsNotifier extends YgoSettingsNotifier {
  @override
  YgoSettingsState build() =>
      const YgoSettingsState(spectateJumpToCurrent: true);
}

/// 记录音效调用时刻 suppress 状态的音效服务：router 的静音包装
/// 在调用 play* 前应已置位 suppress。
class _RecordingSoundService extends YgoSoundService {
  final List<bool> newPhaseSuppressStates = [];
  int duelStartCount = 0;
  int cardDestroyCount = 0;

  @override
  Future<void> playNewPhase() async {
    newPhaseSuppressStates.add(suppress);
  }

  @override
  Future<void> playDuelStart() async {
    duelStartCount++;
  }

  @override
  Future<void> playCardDestroy() async {
    cardDestroyCount++;
  }
}

YgoStocMsg _startMsg() => YgoStocMsg.gameMsg(
  const StocGameMessage(
    func: MSG_START,
    innerMsg: MsgStart(
      playerType: 0,
      life1: 8000,
      life2: 8000,
      deckSize1: 40,
      extraSize1: 15,
      deckSize2: 40,
      extraSize2: 15,
    ),
  ),
);

/// 观战身份开局（playerType 高位 0x10 标记观战）。
YgoStocMsg _observerStartMsg() => YgoStocMsg.gameMsg(
  const StocGameMessage(
    func: MSG_START,
    innerMsg: MsgStart(
      playerType: 0x10,
      life1: 8000,
      life2: 8000,
      deckSize1: 40,
      extraSize1: 15,
      deckSize2: 40,
      extraSize2: 15,
    ),
  ),
);

YgoStocMsg _phaseMsg(int phase) => YgoStocMsg.gameMsg(
  StocGameMessage(
    func: MSG_NEW_PHASE,
    innerMsg: MsgNewPhase(phase: phase),
  ),
);

YgoStocMsg _tossMsg() => YgoStocMsg.gameMsg(
  const StocGameMessage(
    func: MSG_TOSS_COIN,
    innerMsg: MsgTossCoin(player: 0, results: [1]),
  ),
);

YgoStocMsg _winMsg() => YgoStocMsg.gameMsg(
  const StocGameMessage(
    func: MSG_WIN,
    innerMsg: MsgWin(winPlayer: 0, reason: 1),
  ),
);

/// 计时消息：player / leftTime（秒）。
YgoStocMsg _timeMsg({required int player, required int leftTime}) =>
    YgoStocMsg.timeLimit(StocTimeLimit(player: player, leftTime: leftTime));

MsgIdleCmdGroup _idleGroup(
  IdleCmdType type, [
  List<MsgIdleCmdOption>? options,
]) =>
    MsgIdleCmdGroup(type: type, options: options ?? const <MsgIdleCmdOption>[]);

/// 主要阶段指令题面：默认六组全空（= 没有可执行动作，只能推进阶段）。
YgoStocMsg _idleMsg({
  int player = 0,
  bool enableBp = false,
  bool enableEp = true,
  bool withSummon = false,
}) => YgoStocMsg.gameMsg(
  StocGameMessage(
    func: MSG_SELECT_IDLE_CMD,
    innerMsg: MsgSelectIdleCmd(
      player: player,
      commandGroups: [
        _idleGroup(
          IdleCmdType.summon,
          withSummon
              ? [
                  MsgIdleCmdOption(
                    cardInfo: dl.CardInfo(
                      code: 123456,
                      controller: 0,
                      location: 0x02,
                      sequence: 0,
                    ),
                    response: 0,
                  ),
                ]
              : null,
        ),
        _idleGroup(IdleCmdType.spSummon),
        _idleGroup(IdleCmdType.posChange),
        _idleGroup(IdleCmdType.mset),
        _idleGroup(IdleCmdType.sset),
        _idleGroup(IdleCmdType.activate),
      ],
      enableBp: enableBp,
      enableEp: enableEp,
      enableShuffle: false,
    ),
  ),
);

/// 战斗阶段指令题面：默认没有攻击/发动。
YgoStocMsg _battleMsg({
  int player = 0,
  bool enableM2 = true,
  bool enableEp = true,
}) => YgoStocMsg.gameMsg(
  StocGameMessage(
    func: MSG_SELECT_BATTLE_CMD,
    innerMsg: MsgSelectBattleCmd(
      player: player,
      commandGroups: const [
        MsgBattleCmdGroup(type: BattleCmdType.activate, options: []),
        MsgBattleCmdGroup(type: BattleCmdType.attack, options: []),
      ],
      enableM2: enableM2,
      enableEp: enableEp,
    ),
  ),
);

YgoStocMsg _rpsMsg(int player) => YgoStocMsg.gameMsg(
  StocGameMessage(
    func: MSG_ROCK_PAPER_SCISSORS,
    innerMsg: MsgRockPaperScissors(player: player),
  ),
);

YgoStocMsg _randomSelectedMsg() => YgoStocMsg.gameMsg(
  StocGameMessage(
    func: MSG_RANDOM_SELECTED,
    innerMsg: const MsgRandomSelected(
      player: 0,
      count: 2,
      cards: [
        CardLocation(controller: 0, location: 0x02, sequence: 0),
        CardLocation(controller: 0, location: 0x02, sequence: 3),
      ],
    ),
  ),
);

YgoStocMsg _chainNegatedMsg(int chainIndex) => YgoStocMsg.gameMsg(
  StocGameMessage(
    func: MSG_CHAIN_NEGATED,
    innerMsg: MsgChainNegated(chainIndex: chainIndex),
  ),
);

YgoStocMsg _moveMsg(MsgMove msg) =>
    YgoStocMsg.gameMsg(StocGameMessage(func: MSG_MOVE, innerMsg: msg));

YgoStocMsg _summoningMsg(MsgSummoning msg) =>
    YgoStocMsg.gameMsg(StocGameMessage(func: MSG_SUMMONING, innerMsg: msg));

YgoStocMsg _attackDisableMsg() => YgoStocMsg.gameMsg(
  const StocGameMessage(func: MSG_ATTACK_DISABLE, innerMsg: MsgAttackDisable()),
);

YgoStocMsg _chainSolvingMsg(int chainIndex) => YgoStocMsg.gameMsg(
  StocGameMessage(
    func: MSG_CHAIN_SOLVING,
    innerMsg: MsgChainSolving(chainIndex: chainIndex),
  ),
);

YgoStocMsg _missedMsg() => YgoStocMsg.gameMsg(
  const StocGameMessage(
    func: MSG_MISSED_EFFECT,
    innerMsg: MsgMissedEffect(player: 0, code: 89631139),
  ),
);

class _MemoryStorage implements YgoStorage {
  final Map<String, String> strings = {};

  @override
  Future<String> get documentsPath async => '';

  @override
  Future<String?> readString(String path) async => strings[path];

  @override
  Future<void> writeString(String path, String content) async {
    strings[path] = content;
  }

  @override
  Future<Uint8List?> readBytes(String path) async => null;

  @override
  Future<void> writeBytes(String path, List<int> data) async {}

  @override
  Future<bool> exists(String path) async => strings.containsKey(path);

  @override
  Future<void> delete(String path) async => strings.remove(path);

  @override
  Future<List<String>> list(String dirPath) async {
    final prefix = '$dirPath/';
    return strings.keys
        .where((key) => key.startsWith(prefix))
        .map((key) => key.substring(prefix.length))
        .toList();
  }

  @override
  Future<void> createDir(String dirPath) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  YgoSoundService.enabled = false;

  late _FakeDuelService service;
  late ProviderContainer container;

  ProviderContainer makeContainer({
    bool jumpToCurrent = false,
    YgoSoundService? sound,
    DuelRecordingStore? recordingStore,
  }) {
    return ProviderContainer(
      overrides: [
        duelServiceProvider.overrideWithValue(service),
        dataServiceProvider.overrideWithValue(
          YgoDataService(
            cardService: _StubCardService(),
            deckService: _StubDeckService(),
            banlistService: _StubBanlistService(),
          ),
        ),
        ygoSoundServiceProvider.overrideWithValue(sound ?? YgoSoundService()),
        if (jumpToCurrent)
          ygoSettingsProvider.overrideWith(_JumpSettingsNotifier.new),
        if (recordingStore != null)
          duelRecordingStoreProvider.overrideWithValue(recordingStore),
      ],
    );
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    _testCards.clear();
    service = _FakeDuelService();
  });

  tearDown(() => container.dispose());

  // 字段归属：拆分后不再有整份快照 provider，按字段读对应子 provider。
  DuelBoardState board() => container.read(duelBoardProvider);
  DuelStatusState hud() => container.read(duelStatusProvider);
  DuelLpState lp() => container.read(duelLpProvider);
  CardConfirmState confirm() => container.read(cardConfirmProvider);
  DuelChainState chain() => container.read(duelChainProvider);
  DuelLogState log() => container.read(duelLogProvider);

  const location = CardLocation(
    controller: 0,
    location: CARD_ZONE_MZONE,
    sequence: 0,
  );
  MsgSelectChain window({
    bool forced = false,
    int player = 0,
    int special = 0,
  }) => MsgSelectChain(
    player: player,
    chainCount: 1,
    specialCount: special,
    hint0: 0,
    hint1: 0,
    forced: forced,
    chains: [
      MsgSelectChainOption(
        flag: 0,
        isForced: forced,
        code: 123,
        location: location,
        effectDescription: 0,
        response: 0,
      ),
    ],
  );

  test('额外区宿主入场保留素材，按素材序号弹窗选取，取除时不移动宿主', () {
    container = makeContainer();
    final board = container.read(duelBoardProvider.notifier);
    CardLocation at(int zone, int slot, [int? index]) => CardLocation(
      controller: 0,
      location: zone,
      sequence: slot,
      isOverlay: index != null,
      overlaySequence: index ?? 0,
    );
    void move(int code, CardLocation from, CardLocation to) =>
        board.applyMove(MsgMove(code: code, from: from, to: to, reason: 0));
    for (var i = 0; i < 2; i++) {
      move(111 + i, at(CARD_ZONE_MZONE, i), at(CARD_ZONE_EXTRA, 4, i));
    }
    move(333, at(CARD_ZONE_EXTRA, 4), at(CARD_ZONE_MZONE, 5));
    final before = container.read(duelBoardProvider);
    expect(before.fieldCards['0_4_5']?.overlayCount, 2);
    final locs = [at(CARD_ZONE_MZONE, 5, 1), at(CARD_ZONE_MZONE, 5, 0)];
    container
        .read(selectProvider.notifier)
        .applySelectCard(
          MsgSelectCard(
            player: 0,
            cancelable: 0,
            min: 1,
            max: 1,
            count: 2,
            codes: [0, 0],
            locations: locs,
          ),
        );
    final prompt = container.read(selectProvider).currentSelect!;
    expect(resolveInlineSelectActive(prompt, before), isFalse);
    expect(prompt.options.map((o) => o.code), [112, 111]);
    move(0, locs.first, at(CARD_ZONE_GRAVE, 0));
    final after = container.read(duelBoardProvider);
    expect(after.cardMoveEvent?.fromOverlay, true);
    expect(after.cardMoveEvent?.code, 112);
    expect(after.fieldCards['0_4_5']?.code, 333);
    expect(after.fieldCards['0_4_5']?.materials, [111]);
  });

  test('连锁排序逐题匹配效果，候选重排后使用新下标，缺失时恢复手动', () {
    container = makeContainer();
    final select = container.read(selectProvider.notifier);
    select.setChainResponseMode(ChainResponseMode.always);
    container.read(ygoSettingsProvider.notifier).setChainMultiSelect(true);
    MsgSelectChain choices(List<int> ids) => MsgSelectChain(
      player: 0,
      chainCount: ids.length,
      specialCount: 0,
      hint0: 0,
      hint1: 0,
      forced: false,
      chains: [
        for (final (i, id) in ids.indexed)
          MsgSelectChainOption(
            flag: 0,
            isForced: false,
            code: 123,
            location: location,
            effectDescription: id,
            response: i,
          ),
      ],
    );
    select.applySelectChain(choices([1, 2, 3]));
    select.respondChainOrder([
      2,
      0,
      1,
    ], generation: container.read(selectProvider).generation);
    expect(service.lastResponse?.selectSinglePtr, 2);
    service.lastResponse = null;
    select.applySelectChain(choices([2, 1]));
    expect(service.lastResponse?.selectSinglePtr, 1);
    service.lastResponse = null;
    select.applySelectChain(choices([4]));
    expect(service.lastResponse, isNull);
    expect(container.read(selectProvider).currentSelect, isA<ChainPrompt>());
  });

  test('关闭连锁多选（默认）：只提交首个连锁，不排队后续连锁，关闭时清空旧队列', () {
    container = makeContainer();
    final select = container.read(selectProvider.notifier);
    MsgSelectChain choices(List<int> ids) => MsgSelectChain(
      player: 0,
      chainCount: ids.length,
      specialCount: 0,
      hint0: 0,
      hint1: 0,
      forced: false,
      chains: [
        for (final (i, id) in ids.indexed)
          MsgSelectChainOption(
            flag: 0,
            isForced: false,
            code: 123,
            location: location,
            effectDescription: id,
            response: i,
          ),
      ],
    );
    select.applySelectChain(choices([1, 2, 3]));
    select.respondChainOrder([
      2,
      0,
      1,
    ], generation: container.read(selectProvider).generation);
    expect(service.lastResponse?.selectSinglePtr, 2);
    service.lastResponse = null;
    // 默认关闭多选：下一窗口不会自动续答排队的连锁。
    select.applySelectChain(choices([2, 1]));
    expect(service.lastResponse, isNull);
    expect(container.read(selectProvider).currentSelect, isA<ChainPrompt>());
    // 开启多选后排队，再关闭设置应立刻清空队列。
    container.read(ygoSettingsProvider.notifier).setChainMultiSelect(true);
    select.respondChainOrder([
      1,
      0,
    ], generation: container.read(selectProvider).generation);
    expect(service.lastResponse?.selectSinglePtr, 1);
    service.lastResponse = null;
    container.read(ygoSettingsProvider.notifier).setChainMultiSelect(false);
    select.applySelectChain(choices([1, 2]));
    expect(service.lastResponse, isNull);
  });

  test('不响应只放弃本机可选连锁，不生成提示，重试恢复手动选择', () {
    container = makeContainer();
    final select = container.read(selectProvider.notifier);
    select.setChainResponseMode(ChainResponseMode.off);
    select.applySelectChain(window(player: 1));
    expect(service.lastResponse, isNull);
    select.applySelectChain(window());
    expect(service.lastResponse?.selectSinglePtr, -1);
    expect(container.read(selectProvider).currentSelect, isNull);
    service.lastResponse = null;
    select.handleRetry();
    expect(container.read(selectProvider).currentSelect, isA<ChainPrompt>());
    expect(service.lastResponse, isNull);
    select.applySelectChain(window(forced: true));
    expect(container.read(selectProvider).cancelable, isFalse);
    expect(container.read(selectProvider).currentSelect, isA<ChainPrompt>());
    expect(service.lastResponse, isNull);
  });

  test('每次询问保留己方响应，默认智能模式保留对手效果和特殊时点', () {
    container = makeContainer();
    final select = container.read(selectProvider.notifier);
    expect(container.read(selectProvider).chainResponseMode, ChainResponseMode.smart);
    select.setChainResponseMode(ChainResponseMode.always);
    final links = container.read(duelChainProvider.notifier);
    links.applyChaining(const MsgChaining(code: 123, location: location));
    select.applySelectChain(window());
    expect(container.read(selectProvider).currentSelect, isA<ChainPrompt>());
    select.setChainResponseMode(ChainResponseMode.smart);
    expect(service.lastResponse, isNull);
    select.applySelectChain(window(special: 1));
    expect(service.lastResponse, isNull);
    select.applySelectChain(window());
    expect(service.lastResponse?.selectSinglePtr, -1);
    service.lastResponse = null;
    links.applyChaining(
      const MsgChaining(
        code: 456,
        location: CardLocation(
          controller: 1,
          location: CARD_ZONE_MZONE,
          sequence: 1,
        ),
      ),
    );
    select.applySelectChain(window());
    expect(container.read(selectProvider).currentSelect, isA<ChainPrompt>());
    expect(service.lastResponse, isNull);
  });

  test('战报保留行动方和 LP 变化，等待消息不占记录', () {
    container = makeContainer();
    fakeAsync((async) {
      container.read(duelMessageRouterProvider.notifier).start();
      service.emit(
        YgoStocMsg.gameMsg(
          const StocGameMessage(func: MSG_WAITING, innerMsg: MsgWait()),
        ),
      );
      service.emit(
        YgoStocMsg.gameMsg(
          const StocGameMessage(
            func: MSG_DAMAGE,
            innerMsg: MsgDamage(player: 1, value: 800),
          ),
        ),
      );
      async.elapse(const Duration(seconds: 2));
      expect(log().entries.single.action, DuelAction.lp);
      expect(log().entries.single.player, 1);
      expect(log().entries.single.amount, -800);
      expect(log().logs, hasLength(1));
    });
  });

  group('DuelMessageRouter 节奏泵接线', () {
    for (final keepRecording in [true, false]) {
      test('销毁房间时遵循录制开关（保持录制=$keepRecording）', () async {
        final store = DuelRecordingStore(storage: _MemoryStorage());
        container = makeContainer(recordingStore: store);
        await container.read(ygoSettingsProvider.notifier).ensureLoaded();
        container.read(duelMessageRouterProvider.notifier)
          ..start()
          ..startRecording();
        service.emit(_startMsg());
        if (!keepRecording) {
          container.read(ygoSettingsProvider.notifier).setRecordDuels(false);
        }
        container.invalidate(duelMessageRouterProvider);
        await pumpEventQueue();
        expect(await store.list(), hasLength(keepRecording ? 1 : 0));
      });
    }
    test('开启录制后房间握手与单局消息自动保存为一份录像', () async {
      final storage = _MemoryStorage();
      final store = DuelRecordingStore(storage: storage);
      container = makeContainer(recordingStore: store);
      final router = container.read(duelMessageRouterProvider.notifier);
      router.start();
      router.startRecording(roomName: '录制测试');
      service.emit(YgoStocMsg.joinGame(const StocJoinGame()));
      service.emit(
        YgoStocMsg.typeChange(const StocTypeChange(isHost: true, selfType: 0)),
      );
      service.emit(
        YgoStocMsg.hsPlayerEnter(const StocHsPlayerEnter(name: '我', pos: 0)),
      );
      service.emit(
        YgoStocMsg.hsPlayerEnter(const StocHsPlayerEnter(name: '对手', pos: 1)),
      );
      service.emit(_startMsg());
      service.emit(_winMsg());
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final saved = await store.list();
      expect(saved, hasLength(1));
      expect(saved.single.roomName, '录制测试');
      expect(saved.single.finished, isTrue);
      expect(saved.single.messages.first.protoId, STOC_JOIN_GAME);
      expect(saved.single.messages.last.decode().gameMsg?.func, MSG_WIN);
      expect(hud().duelResult, isNotNull);
    });

    test('MSG_NEW_PHASE 由队列驱动：首条直通，后续按节奏应用', () {
      container = makeContainer();
      fakeAsync((async) {
        final router = container.read(duelMessageRouterProvider.notifier);
        router.start();

        service.emit(_phaseMsg(PHASE_DRAW));
        // 假服务的 onDuelPhaseMessage 是空流：相位若仍走独立流则永远不更新。
        expect(hud().phase, DuelPhase.dp, reason: '队列空闲时首条直通');

        service.emit(_phaseMsg(PHASE_MAIN1));
        expect(hud().phase, DuelPhase.dp, reason: '第二条应排队等待节奏');
        async.elapse(const Duration(milliseconds: 119));
        expect(hud().phase, DuelPhase.dp);
        async.elapse(const Duration(milliseconds: 1));
        expect(hud().phase, DuelPhase.m1);
      });
    });

    test('MSG_START 清空残留队列：排队中的上局消息被丢弃', () {
      container = makeContainer();
      fakeAsync((async) {
        final router = container.read(duelMessageRouterProvider.notifier);
        router.start();

        service.emit(_startMsg()); // 第一局开始（直通，随后进入 120ms 冷却）
        service.emit(_tossMsg()); // 冷却窗口内 → 入队
        async.elapse(const Duration(milliseconds: 120)); // 消费 → 战报 +1
        service.emit(_tossMsg()); // 冷却窗口内 → 入队（等待 120ms）
        service.emit(_startMsg()); // Match 第二局：清队（丢弃上一条） + 直通
        async.elapse(const Duration(seconds: 10));

        final hudState = hud();
        final tossLogs = log().logs.where((l) => l.contains('抛硬币')).length;
        expect(tossLogs, 1, reason: '排队中的上局抛硬币应被 MSG_START 清队丢弃');
        expect(lp().startLp, 8000, reason: '第二局 MSG_START 已应用');
        expect(hudState.phase, DuelPhase.idle, reason: 'handleStart 重置阶段');
      });
    });

    test('观战 + 跳到当前局面：积压爆发静默同步落位，尾部仍按节奏播放', () {
      final sound = _RecordingSoundService();
      container = makeContainer(jumpToCurrent: true, sound: sound);
      fakeAsync((async) {
        final router = container.read(duelMessageRouterProvider.notifier);
        router.start();

        service.emit(_observerStartMsg()); // 观战身份 → jump 生效（直通，带音效）
        expect(sound.duelStartCount, 1);

        // 30 条阶段消息爆发：积压到 21 时触发 jump 清场，静音同步消费。
        for (var i = 0; i < 30; i++) {
          service.emit(_phaseMsg(PHASE_BATTLE));
        }

        expect(hud().phase, DuelPhase.bp, reason: 'jump 应同步追平到最新阶段');
        expect(sound.newPhaseSuppressStates.length, 21);
        expect(
          sound.newPhaseSuppressStates.every((s) => s),
          isTrue,
          reason: 'jump 清场期间的音效调用应处于 suppress',
        );

        // 尾部不足阈值的 9 条仍按节奏播放（不静音）。
        async.elapse(const Duration(milliseconds: 120));
        expect(sound.newPhaseSuppressStates.last, isFalse);
        async.elapse(const Duration(seconds: 10));
      });
    });

    test('玩家对局不受观战开关影响：jump 设置开启仍按节奏播放', () {
      final sound = _RecordingSoundService();
      container = makeContainer(jumpToCurrent: true, sound: sound);
      fakeAsync((async) {
        final router = container.read(duelMessageRouterProvider.notifier);
        router.start();

        service.emit(_startMsg()); // playerType 0 = 玩家身份
        for (var i = 0; i < 25; i++) {
          service.emit(_phaseMsg(PHASE_BATTLE));
        }

        expect(hud().phase, DuelPhase.idle, reason: '玩家对局不触发 jump，阶段消息仍排队');

        async.elapse(const Duration(milliseconds: 120));
        expect(hud().phase, DuelPhase.bp, reason: '按节奏消费第一条');
        expect(sound.newPhaseSuppressStates, [
          false,
        ], reason: '玩家对局音效不 suppress');

        async.elapse(const Duration(seconds: 30));
      });
    });

    test('MSG_WIN 排队未消费时 hasPendingWin=true，flushPendingMessages 静音落位终局', () {
      container = makeContainer();
      fakeAsync((async) {
        final router = container.read(duelMessageRouterProvider.notifier);
        router.start();

        service.emit(_startMsg()); // 直通 + 120ms 冷却窗口
        service.emit(_winMsg()); // 冷却窗口内 → 排队未消费

        expect(hud().duelResult, isNull, reason: '节奏未到，结果仍排在泵队列里');
        expect(router.hasPendingWin, isTrue, reason: 'MSG_WIN 入队即置位');

        // 断连结算收尾（房间页 RoomNotJoined 且 hold 命中时的调用）：
        // 同步静音排空，终局立即落位，不等节奏泵慢慢播完。
        router.flushPendingMessages();
        expect(router.hasPendingWin, isFalse, reason: '消费后清除');
        expect(hud().duelResult, isNotNull, reason: 'flush 后 duelResult 立即可读');

        async.elapse(const Duration(seconds: 5)); // 确认无残留定时器
      });
    });

    test('MSG_START 局间重开复位 hasPendingWin（上局排队结果被清队丢弃）', () {
      container = makeContainer();
      fakeAsync((async) {
        final router = container.read(duelMessageRouterProvider.notifier);
        router.start();

        service.emit(_startMsg()); // 第一局（直通 + 冷却）
        service.emit(_winMsg()); // 上局结果排队未消费
        expect(router.hasPendingWin, isTrue);

        service.emit(_startMsg()); // Match 第二局：清队 + 复位
        expect(router.hasPendingWin, isFalse, reason: '第二局不得带上局 pendingWin');
        expect(hud().duelResult, isNull, reason: '上局排队结果已被清队丢弃');

        async.elapse(const Duration(seconds: 5));
      });
    });

    test('STOC_TIME_LIMIT 直通：队列积压时计时立即应用（特征测试，改动前后均通过）', () {
      container = makeContainer();
      fakeAsync((async) {
        final router = container.read(duelMessageRouterProvider.notifier);
        router.start();

        service.emit(_startMsg()); // myController=0（直通，随后进入冷却）
        service.emit(_phaseMsg(PHASE_DRAW)); // 冷却窗口内 → 入队
        service.emit(_phaseMsg(PHASE_MAIN1)); // 入队（积压 2）
        service.emit(
          YgoStocMsg.timeLimit(const StocTimeLimit(player: 0, leftTime: 5)),
        );

        // 不流逝时间：计时应立即生效（绕过队列），阶段消息仍排队未应用。
        expect(hud().selfTimeLeft, 5, reason: 'TIME_LIMIT 不入队，立即应用');
        expect(hud().phase, DuelPhase.idle, reason: '排队消息不受影响');

        // 队列按节奏消费：120ms 后 dp 应用，m1 仍在排队。
        async.elapse(const Duration(milliseconds: 120));
        expect(hud().phase, DuelPhase.dp);

        // 排空队列并耗尽倒计时（每秒 -1，5 秒后自停），避免 fakeAsync
        // 结束时仍有 pending Timer。
        async.elapse(const Duration(seconds: 30));
      });
    });
  });

  // ── 入场演出闸门：加载页还在台上时，画面外一声不吭 ──
  //
  // 线上症状：随机对战在大厅等人超过 8 秒后，加载页刚开播就听到对面
  // 召唤 / 发动卡片。根因是「暂停」只是泵上的一次性标志，会被断连清场、
  // pump 重建、房间页的帧后兜底等路径悄悄顶开。闸门把这些路径统一收口。
  group('DuelMessageRouter 入场闸门', () {
    test('闸门压着时消息只入队，放开后按节奏补齐（不丢状态）', () {
      container = makeContainer();
      fakeAsync((async) {
        final router = container.read(duelMessageRouterProvider.notifier);
        router.start();
        router.pauseMessageConsumption();

        service.emit(_startMsg());
        service.emit(_phaseMsg(PHASE_DRAW));
        expect(router.isConsumptionGated(), isTrue);
        expect(hud().phase, DuelPhase.idle, reason: '一条都不许消费');

        // 入场演出 2.7 秒：画面外不该有任何动静。
        async.elapse(const Duration(seconds: 3));
        expect(hud().phase, DuelPhase.idle);

        router.resumeMessageConsumption();
        expect(router.isConsumptionGated(), isFalse);
        async.elapse(Duration.zero);
        expect(lp().startLp, 8000, reason: 'MSG_START 补齐，初始事实不丢');
        async.elapse(const Duration(milliseconds: 120));
        expect(hud().phase, DuelPhase.dp, reason: '阶段消息按原顺序补齐');
        async.elapse(const Duration(seconds: 10));
      });
    });

    test('闸门压着时断连清场：状态落位但音效全静默，且闸门不被顶开', () {
      final sound = _RecordingSoundService();
      container = makeContainer(sound: sound);
      fakeAsync((async) {
        final router = container.read(duelMessageRouterProvider.notifier);
        router.start();
        router.pauseMessageConsumption();

        service.emit(_startMsg());
        service.emit(_phaseMsg(PHASE_DRAW));
        service.emit(_phaseMsg(PHASE_MAIN1));

        // 房间页在 RoomNotJoined + hold 命中时的收尾路径：它会临时把
        // pump.paused 打开以同步排空，绝不能因此把声音漏到加载页上。
        router.flushPendingMessages();

        expect(hud().phase, DuelPhase.m1, reason: '静默清场仍要把状态落位');
        expect(sound.newPhaseSuppressStates, hasLength(2));
        expect(
          sound.newPhaseSuppressStates.every((s) => s),
          isTrue,
          reason: '闸门压着时即便清场，音效也必须静默',
        );
        expect(router.isConsumptionGated(), isTrue, reason: '清场不能把总闸顶开');

        // 画面还没来：后续消息继续攒着，不出声。
        service.emit(_phaseMsg(PHASE_BATTLE));
        async.elapse(const Duration(seconds: 3));
        expect(sound.newPhaseSuppressStates, hasLength(2));

        router.resumeMessageConsumption();
        async.elapse(const Duration(seconds: 10));
      });
    });

    test('闸门压着时重建泵（重连 / 重进房）：新泵仍被压住', () {
      final sound = _RecordingSoundService();
      container = makeContainer(sound: sound);
      fakeAsync((async) {
        final router = container.read(duelMessageRouterProvider.notifier);
        router.start();
        router.pauseMessageConsumption();

        // start() 可重入：旧泵连同它的 paused 标志一起被销毁。
        router.start();

        service.emit(_startMsg());
        service.emit(_phaseMsg(PHASE_DRAW));
        expect(hud().phase, DuelPhase.idle, reason: '新泵默认不暂停，闸门必须补上');
        expect(sound.newPhaseSuppressStates, isEmpty, reason: '重建后不能直通出声');

        router.resumeMessageConsumption();
        async.elapse(const Duration(seconds: 5));
        expect(hud().phase, DuelPhase.dp);
      });
    });

    test('重复 pause / resume 幂等：不叠加、不重复消费', () {
      container = makeContainer();
      fakeAsync((async) {
        final router = container.read(duelMessageRouterProvider.notifier);
        router.start();
        router.pauseMessageConsumption();
        router.pauseMessageConsumption();

        service.emit(_startMsg());
        service.emit(_phaseMsg(PHASE_DRAW));
        async.elapse(const Duration(seconds: 3));
        expect(hud().phase, DuelPhase.idle);

        router.resumeMessageConsumption();
        router.resumeMessageConsumption();
        async.elapse(const Duration(seconds: 5));
        expect(lp().startLp, 8000);
        expect(hud().phase, DuelPhase.dp);
      });
    });
  });

  group('场地状态同步', () {
    test('TAG_SWAP / DECK_TOP / 连锁无效', () {
      container = makeContainer();
      // MSG_START 的 board 段（复合消息由 router 编排）；随后逐条验证各子 provider。
      final boardN = container.read(duelBoardProvider.notifier);
      boardN.applyStart(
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

      boardN.applyTagSwap(
        const MsgTagSwap(
          player: 0,
          mainCount: 35,
          extraCount: 10,
          extraFaceUpPendulumCount: 0,
          handCount: 2,
          topCode: 123,
          handCodes: [111, 222],
          extraCodes: [333],
        ),
      );
      expect(board().selfHand, [111, 222]);
      expect(board().selfDeck, 35);
      // topCode 随 Tag 换人下发，属确认层的「公开卡组顶」（正式路径由
      // router 在 applyTagSwap 之后调 setDeckTop，这里直接驱动同一入口）。
      container
          .read(cardConfirmProvider.notifier)
          .setDeckTop(player: 0, code: 123);
      expect(confirm().deckTops[0]?.code, 123);

      // MSG_DECK_TOP 整条消息归确认层（状态 + 战报 + 提醒）。
      container
          .read(cardConfirmProvider.notifier)
          .handleDeckTop(
            const MsgDeckTop(
              player: 0,
              sequence: 0,
              code: 444,
              isReversed: true,
            ),
          );
      expect(confirm().deckTops[0]?.code, 444);
      expect(confirm().deckTops[0]?.isReversed, isTrue);

      final chainN = container.read(duelChainProvider.notifier);
      chainN.applyChaining(
        const MsgChaining(
          code: 1,
          location: CardLocation(controller: 0, location: 0x04, sequence: 0),
        ),
      );
      chainN.negateChain(0);
      expect(chain().chains.single.negated, isTrue);

      // 协议 chaincount 从 1 起：MSG 的 1 对应 chains[0]。
      container.dispose();
      container = makeContainer();
      fakeAsync((async) {
        final router = container.read(duelMessageRouterProvider.notifier);
        router.start();
        container
            .read(duelChainProvider.notifier)
            .applyChaining(
              const MsgChaining(
                code: 1,
                location: CardLocation(
                  controller: 0,
                  location: 0x04,
                  sequence: 0,
                ),
              ),
            );
        service.emit(_chainNegatedMsg(1));
        expect(chain().chains.single.negated, isTrue);
        async.elapse(const Duration(seconds: 3));
      });
    });
  });

  group('等待对手标记', () {
    test('MSG_ROCK_PAPER_SCISSORS：本机出题并回一字节；对手请求忽略', () {
      container = makeContainer();
      fakeAsync((async) {
        final router = container.read(duelMessageRouterProvider.notifier);
        router.start();

        service.emit(_rpsMsg(0));
        expect(
          (container.read(randomEventProvider).event as RpsChallenge?)?.player,
          0,
        );

        container
            .read(randomEventProvider.notifier)
            .respondRockPaperScissors(HandType.scissors);
        expect(service.lastResponse?.selectRpsHand, 1);
        expect(
          container.read(randomEventProvider).event,
          isNot(isA<RpsChallenge>()),
        );

        // 猜拳出拳即收题面，不参与 MSG_RETRY 重开（random 层只管展示+回包）。
        container.read(selectProvider.notifier).handleRetry();
        expect(container.read(randomEventProvider).event, isNull);

        // 对手的出题不下发给本机（AI 房防闪窗）。
        service.emit(_rpsMsg(1));
        async.elapse(const Duration(seconds: 1));
        expect(
          container.read(randomEventProvider).event,
          isNot(isA<RpsChallenge>()),
        );
        async.elapse(const Duration(seconds: 3));
      });
    });

    test('MSG_RETRY 重开刚刚被拒的通用窗口', () {
      container = makeContainer();
      final selectN = container.read(selectProvider.notifier);
      selectN.setSelect(const CardPrompt());
      selectN.respondSelectCard(const [0]);
      expect(container.read(selectProvider).currentSelect, isNull);

      selectN.handleRetry();
      expect(container.read(selectProvider).currentSelect, isA<CardPrompt>());
    });

    test('对手的选择窗口不弹给本机（AI 房防闪窗）', () {
      container = makeContainer();
      fakeAsync((async) {
        final router = container.read(duelMessageRouterProvider.notifier);
        router.start();
        // 对手（player=1）的指令题面：归属判断在 router 的调用处，不进本机题面。
        service.emit(_idleMsg(player: 1));
        expect(container.read(selectProvider).currentSelect, isNull);
        expect(container.read(selectProvider).hasIdleCommand, isFalse);
        async.elapse(const Duration(seconds: 3));
      });
    });

    test('MSG_MISSED_EFFECT 进入场地提醒并自动消失', () {
      container = makeContainer();
      fakeAsync((async) {
        final router = container.read(duelMessageRouterProvider.notifier);
        router.start();
        service.emit(_missedMsg());
        expect(container.read(duelLogProvider).notice?.text, contains('错过时点'));
        async.elapse(const Duration(seconds: 3));
        expect(container.read(duelLogProvider).notice, isNull);
      });
    });
  });

  group('随机判定消息', () {
    test('猜拳出题期间其他随机事件不顶掉题面（否则回包通道丢失）', () {
      container = makeContainer();
      fakeAsync((async) {
        final randomN = container.read(randomEventProvider.notifier);
        randomN.showRpsChallenge(0);

        randomN.showCoin(const MsgTossCoin(player: 0, results: [1]));

        expect(container.read(randomEventProvider).event, isA<RpsChallenge>());
        async.elapse(const Duration(seconds: 3));
      });
    });

    test('MSG_RANDOM_SELECTED 交给随机层揭示，战报仍留痕', () {
      container = makeContainer();
      fakeAsync((async) {
        final router = container.read(duelMessageRouterProvider.notifier);
        router.start();

        service.emit(_randomSelectedMsg());

        final event = container.read(randomEventProvider).event;
        expect(event, isA<RandomSelected>());
        expect((event! as RandomSelected).count, 2);
        // 留痕：战报有记录；展示：归随机层，不再单独发 toast。
        expect(log().logs.last, contains('随机选中'));
        expect(container.read(duelLogProvider).notice, isNull);
        async.elapse(const Duration(seconds: 3));
      });
    });
  });

  group('卡死兜底（超时前自动推进题面）', () {
    test('无牌可动 + 计时将尽 → 自动结束回合', () {
      container = makeContainer();
      fakeAsync((async) {
        final router = container.read(duelMessageRouterProvider.notifier);
        router.start();

        service.emit(_idleMsg());
        expect(container.read(selectProvider).hasIdleCommand, isTrue);

        service.emit(_timeMsg(player: 0, leftTime: 5));
        expect(service.lastResponse?.selectIdleCmdCode, 7);
        async.elapse(const Duration(seconds: 3));
      });
    });

    test('有可召唤的卡时不代为推进（玩家可能在思考）', () {
      container = makeContainer();
      fakeAsync((async) {
        final router = container.read(duelMessageRouterProvider.notifier);
        router.start();

        service.emit(_idleMsg(withSummon: true));
        expect(container.read(selectProvider).selectedIdleActions, isNotEmpty);

        service.emit(_timeMsg(player: 0, leftTime: 5));
        expect(service.lastResponse, isNull);
        async.elapse(const Duration(seconds: 3));
      });
    });

    test('对手的计时不为本机推进题面', () {
      container = makeContainer();
      fakeAsync((async) {
        final router = container.read(duelMessageRouterProvider.notifier);
        router.start();

        service.emit(_idleMsg());
        service.emit(_timeMsg(player: 1, leftTime: 2));
        expect(service.lastResponse, isNull);
        async.elapse(const Duration(seconds: 3));
      });
    });

    test('战斗阶段无攻击 → 进入主要阶段 2（保留盖卡机会）', () {
      container = makeContainer();
      fakeAsync((async) {
        final router = container.read(duelMessageRouterProvider.notifier);
        router.start();

        service.emit(_battleMsg());
        expect(container.read(selectProvider).hasBattleCommand, isTrue);

        service.emit(_timeMsg(player: 0, leftTime: 3));
        expect(service.lastResponse?.selectBattleCmdValue, 2);
        async.elapse(const Duration(seconds: 3));
      });
    });
  });

  group('连锁栈状态（结算进度 + 失败类型）', () {
    test('SOVLING/SOLVED 推进逐环进度，发动无效与效果无效分开记录', () {
      container = makeContainer();
      fakeAsync((async) {
        final chainN = container.read(duelChainProvider.notifier);

        // 两环：协议 chainIndex 从 1 起 → 内部下标 0/1。
        chainN.applyChaining(
          const MsgChaining(
            code: 89631139,
            location: CardLocation(controller: 0, location: 0x08, sequence: 0),
          ),
        );
        chainN.applyChaining(
          const MsgChaining(
            code: 46986414,
            location: CardLocation(controller: 1, location: 0x08, sequence: 1),
          ),
        );
        expect(container.read(duelChainProvider).chains, hasLength(2));
        expect(container.read(duelChainProvider).solvingIndex, isNull);

        // 逆序处理：先 CL2。
        chainN.handleChainSolving(const MsgChainSolving(chainIndex: 2));
        expect(container.read(duelChainProvider).solvingIndex, 1);

        // CL2 的效果被无效（MSG_CHAIN_DISABLED）：只标 disabled，不动 negated。
        chainN.negateChain(1, disabled: true);
        chainN.handleChainSolved(const MsgChainSolved(solvedIndex: 2));
        final afterCl2 = container.read(duelChainProvider);
        expect(afterCl2.solvingIndex, isNull);
        expect(afterCl2.chains[1].disabled, isTrue);
        expect(afterCl2.chains[1].negated, isFalse);
        expect(afterCl2.chains[1].solved, isTrue);
        expect(afterCl2.chains[0].solved, isFalse);

        // 再处理 CL1：发动被无效（MSG_CHAIN_NEGATED）。
        chainN.handleChainSolving(const MsgChainSolving(chainIndex: 1));
        expect(container.read(duelChainProvider).solvingIndex, 0);
        chainN.negateChain(0);
        final afterNegate = container.read(duelChainProvider);
        expect(afterNegate.chains[0].negated, isTrue);
        expect(afterNegate.chains[0].disabled, isFalse);

        // 连锁结束：清栈并复位结算进度。
        chainN.handleChainEnd(null);
        final ended = container.read(duelChainProvider);
        expect(ended.chains, isEmpty);
        expect(ended.solvingIndex, isNull);

        async.elapse(const Duration(seconds: 3));
      });
    });
  });

  group('关系反馈时效（目标环/取对象连线不滞留）', () {
    test('BECOME_TARGET / CARD_TARGET 2.4s 后自动清空，装备连线保留', () {
      container = makeContainer();
      fakeAsync((async) {
        final boardN = container.read(duelBoardProvider.notifier);

        boardN.applyBecomeTarget(
          const MsgBecomeTarget(
            count: 1,
            locations: [
              CardLocation(controller: 0, location: 0x04, sequence: 0),
            ],
          ),
        );
        boardN.applyCardTarget(
          const MsgCardTarget(
            source: CardLocation(controller: 0, location: 0x08, sequence: 0),
            target: CardLocation(controller: 0, location: 0x04, sequence: 0),
          ),
        );
        boardN.applyEquip(
          const MsgEquip(
            source: CardLocation(controller: 0, location: 0x08, sequence: 1),
            target: CardLocation(controller: 0, location: 0x04, sequence: 0),
          ),
        );
        expect(container.read(duelBoardProvider).effectTargetKeys, isNotEmpty);
        expect(
          container
              .read(duelBoardProvider)
              .cardLinks
              .where((l) => l.kind == DuelCardLinkKind.cardTarget),
          hasLength(1),
        );

        // 到期：目标环与取对象连线消失，装备关系留下。
        async.elapse(const Duration(milliseconds: 2400));
        final after = container.read(duelBoardProvider);
        expect(after.effectTargetKeys, isEmpty);
        expect(
          after.cardLinks.where((l) => l.kind == DuelCardLinkKind.cardTarget),
          isEmpty,
        );
        expect(
          after.cardLinks.where((l) => l.kind == DuelCardLinkKind.equip),
          hasLength(1),
        );
        async.elapse(const Duration(seconds: 1));
      });
    });
  });

  group('破坏 / 无效 / 效果不处理 结果表现', () {
    test('MSG_MOVE 仅真实破坏才播破坏音效、提醒并写细分文案', () async {
      final sound = _RecordingSoundService();
      container = makeContainer(sound: sound);
      _testCards[6001] = const CardInfo(
        code: 6001,
        type: 0x2 | 0x20000, // 永续魔法
        name: '电子暗黑世界',
      );
      await container.read(dataServiceProvider).getCard(6001);

      fakeAsync((async) {
        final router = container.read(duelMessageRouterProvider.notifier);
        router.start();

        // 普通送墓（reason=0）：只写旧口径战报，不播破坏音效/不弹提醒。
        service.emit(
          _moveMsg(
            const MsgMove(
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
              reason: 0,
            ),
          ),
        );
        async.elapse(const Duration(milliseconds: 130));
        expect(sound.cardDestroyCount, 0);
        expect(log().notice, isNull);
        expect(log().logs.last, contains('电子暗黑世界 送入墓地。'));

        // 效果破坏（0x41 = REASON_EFFECT | REASON_DESTROY）。
        service.emit(
          _moveMsg(
            const MsgMove(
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
            ),
          ),
        );
        async.elapse(const Duration(milliseconds: 130));
        expect(board().cardMoveEvent!.isEffectDestroyed, isTrue);
        expect(sound.cardDestroyCount, 1);
        expect(log().notice?.text, '电子暗黑世界 被效果破坏，送入墓地');
        expect(log().logs.last, contains('电子暗黑世界 被效果破坏，送入墓地。'));
        async.elapse(const Duration(seconds: 3));
      });
    });

    test('召唤中卡离场判定召唤无效并取消待播特效', () async {
      container = makeContainer();
      _testCards[7001] = const CardInfo(
        code: 7001,
        type: 0x1, // 通常怪兽
        name: '电子龙',
      );
      await container.read(dataServiceProvider).getCard(7001);

      fakeAsync((async) {
        final router = container.read(duelMessageRouterProvider.notifier);
        router.start();

        service.emit(
          _summoningMsg(
            const MsgSummoning(
              code: 7001,
              location: CardLocation(
                controller: 0,
                location: CARD_ZONE_MZONE,
                sequence: 0,
              ),
            ),
          ),
        );
        async.elapse(const Duration(milliseconds: 130));
        expect(board().lastSummonKey, '0_4_0');
        final summonTick = board().summonEffectTick;

        // 收到 MSG_SUMMONED 前卡离场：召唤无效，不播完成特效。
        service.emit(
          _moveMsg(
            const MsgMove(
              code: 7001,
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
              reason: 0,
            ),
          ),
        );
        async.elapse(const Duration(milliseconds: 130));
        expect(board().lastSummonKey, isNull);
        expect(board().summonEffectTick, summonTick);
        expect(log().notice?.text, '召唤无效：电子龙');
        expect(log().logs.any((l) => l.contains('召唤无效')), isTrue);
        async.elapse(const Duration(seconds: 3));
      });
    });

    test('MSG_ATTACK_DISABLE 写入战报并弹出攻击无效提醒', () {
      container = makeContainer();
      fakeAsync((async) {
        final router = container.read(duelMessageRouterProvider.notifier);
        router.start();

        service.emit(_attackDisableMsg());
        expect(log().notice?.text, '此次攻击无效');
        expect(log().logs.last, '此次攻击无效。');
        async.elapse(const Duration(seconds: 3));
      });
    });

    test('永续魔法结算前离场：标记效果不处理并提示，区别于发动/效果无效', () async {
      container = makeContainer();
      _testCards[6001] = const CardInfo(
        code: 6001,
        type: 0x2 | 0x20000, // 永续魔法
        name: '电子暗黑世界',
      );
      await container.read(dataServiceProvider).getCard(6001);

      fakeAsync((async) {
        final router = container.read(duelMessageRouterProvider.notifier);
        router.start();
        final boardN = container.read(duelBoardProvider.notifier);
        final chainN = container.read(duelChainProvider.notifier);

        // 永续魔法发动并留在场上。
        boardN.applyMove(
          const MsgMove(
            code: 6001,
            from: CardLocation(
              controller: 0,
              location: CARD_ZONE_HAND,
              sequence: 0,
            ),
            to: CardLocation(
              controller: 0,
              location: CARD_ZONE_SZONE,
              sequence: 0,
              position: POS_FACEUP,
            ),
            reason: 0,
          ),
        );
        chainN.applyChaining(
          const MsgChaining(
            code: 6001,
            location: CardLocation(
              controller: 0,
              location: CARD_ZONE_SZONE,
              sequence: 0,
            ),
          ),
        );

        // 仍在场上：正常结算提示。
        service.emit(_chainSolvingMsg(1));
        expect(chain().chains.single.notResolved, isFalse);
        expect(log().notice?.text, '处理连锁 1：电子暗黑世界');
        async.elapse(const Duration(milliseconds: 130));

        // 结算前被效果破坏送墓：效果不处理，不标发动无效/效果无效。
        boardN.applyMove(
          const MsgMove(
            code: 6001,
            from: CardLocation(
              controller: 0,
              location: CARD_ZONE_SZONE,
              sequence: 0,
            ),
            to: CardLocation(
              controller: 0,
              location: CARD_ZONE_GRAVE,
              sequence: 0,
              position: POS_FACEUP,
            ),
            reason: 65,
          ),
        );
        service.emit(_chainSolvingMsg(1));
        expect(chain().chains.single.notResolved, isTrue);
        expect(chain().chains.single.negated, isFalse);
        expect(chain().chains.single.disabled, isFalse);
        expect(log().notice?.text, '连锁 1 效果不处理：电子暗黑世界');
        expect(log().logs.last, contains('效果不处理'));
        async.elapse(const Duration(seconds: 3));
      });
    });
  });
}
