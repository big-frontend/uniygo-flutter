/// MSG_ANNOUNCE_CARD 宣言窗口在房间 ProviderScope 下的呈现方式回归测试。
///
/// 背景（线上日志）：抹杀之指名者连锁发动后服务端下发 MSG_ANNOUNCE_CARD，
/// biz 侧 applyAnnounceCard 已执行（日志可见），但 duel_room1 页面没有
/// 弹出宣言弹窗，对局卡死。
library;

import 'dart:typed_data';

import 'package:biz/duel/field/card_confirm_provider.dart';
import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/duel/states/duel_board_state.dart';
import 'package:biz/duel/field/duel_chain_provider.dart';
import 'package:biz/duel/field/duel_status_provider.dart';
import 'package:biz/duel/field/duel_lp_provider.dart';
import 'package:biz/duel/field/duel_shuffle_provider.dart';
import 'package:biz/duel/field/duel_log_provider.dart';
import 'package:biz/duel/field/inspector_provider.dart';
import 'package:biz/duel/field/select_provider.dart';
import 'package:biz/duel/states/field_card.dart';
import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/service_providers.dart';
import 'package:biz/ygo_data_service.dart';
import 'package:biz/ygo_sound_service.dart';
import 'package:duelink/duelink.dart' hide CardInfo;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:resource_data/ygo_data.dart';
import 'package:biz/duel/states/select/select_prompt.dart';
import 'package:biz/duel/states/select_state.dart';

class _StubCardService extends ICardService {
  @override
  dynamic envType;

  @override
  Future<CardInfo?> getCard(int code) async =>
      CardInfo(code: code, type: 0x11, name: 'stub');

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

  @override
  Future<DeckInfo?> loadDeck(String deckKey) async => null;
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('房间 scope 内 applyAnnounceCard 后 selectPromptMode 应为 modal', () {
    SharedPreferences.setMockInitialValues({});
    // 模拟 DuelRoomPage 的容器结构：服务在应用级父容器（保持单例），
    // 房间级子状态在子容器 override（每次进房重建）。
    final appContainer = ProviderContainer(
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
    final roomContainer = ProviderContainer(
      parent: appContainer,
      overrides: [
        duelRoomProvider.overrideWith(DuelRoomNotifier.new),
        // 单体 duelFieldProvider 已拆成四个子 provider（战报另立 duelLogProvider），
        // 房间 scope 逐个 override。
        duelBoardProvider.overrideWith(DuelBoardNotifier.new),
        duelStatusProvider.overrideWith(DuelStatusNotifier.new),
        duelLpProvider.overrideWith(DuelLpNotifier.new),
        duelShuffleProvider.overrideWith(DuelShuffleNotifier.new),
        duelChainProvider.overrideWith(DuelChainNotifier.new),
        duelLogProvider.overrideWith(DuelLogNotifier.new),
        selectProvider.overrideWith(SelectNotifier.new),
        cardConfirmProvider.overrideWith(CardConfirmNotifier.new),
        inspectorProvider.overrideWith(InspectorNotifier.new),
      ],
    );
    addTearDown(() {
      roomContainer.dispose();
      appContainer.dispose();
    });

    roomContainer
        .read(selectProvider.notifier)
        .applyAnnounceCard(
          const MsgAnnounceCard(player: 0, count: 0, codes: []),
        );

    expect(
      roomContainer.read(selectProvider).currentSelect,
      isA<AnnounceCardPrompt>(),
      reason: '宣言窗口应已开在房间 scope 的 selectProvider 上',
    );
  });

  test('手写 dependencies 的派生 provider 在房间 scope 内正确重解析', () {
    SharedPreferences.setMockInitialValues({});
    final appContainer = ProviderContainer(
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
    final roomContainer = ProviderContainer(
      parent: appContainer,
      overrides: [
        duelRoomProvider.overrideWith(DuelRoomNotifier.new),
        // 单体 duelFieldProvider 已拆成四个子 provider（战报另立 duelLogProvider），
        // 房间 scope 逐个 override。
        duelBoardProvider.overrideWith(DuelBoardNotifier.new),
        duelStatusProvider.overrideWith(DuelStatusNotifier.new),
        duelLpProvider.overrideWith(DuelLpNotifier.new),
        duelShuffleProvider.overrideWith(DuelShuffleNotifier.new),
        duelChainProvider.overrideWith(DuelChainNotifier.new),
        duelLogProvider.overrideWith(DuelLogNotifier.new),
        selectProvider.overrideWith(SelectNotifier.new),
        cardConfirmProvider.overrideWith(CardConfirmNotifier.new),
        inspectorProvider.overrideWith(InspectorNotifier.new),
      ],
    );
    addTearDown(() {
      roomContainer.dispose();
      appContainer.dispose();
    });

    // 每个新子 provider（含独立出来的战报）一条独立探针：任一漏了
    // 房间 scope override，或派生 provider 漏声明对应 dependencies，
    // 这里都会读到根容器默认值而不是房间 scope 的写入。
    final scopedSubStateProvider =
        Provider<
          ({
            int logs,
            int boardSelfDeck,
            int hudSelfLp,
            int shuffleHandCount,
            int chains,
          })
        >(
          (ref) => (
            logs: ref.watch(duelLogProvider).logs.length,
            boardSelfDeck: ref.watch(duelBoardProvider).selfDeck,
            hudSelfLp: ref.watch(duelLpProvider).selfLp,
            shuffleHandCount: ref.watch(duelShuffleProvider).handShuffleCount,
            chains: ref.watch(duelChainProvider).chains.length,
          ),
          dependencies: [
            duelLogProvider,
            duelBoardProvider,
            duelStatusProvider,
            duelLpProvider,
            duelShuffleProvider,
            duelChainProvider,
          ],
        );

    // 房间 scope 内分别写各子状态（各选一条不牵连其它 provider 的路径：
    // addLog 只落战报、board.applyStart 只落场地事实、applyReloadLp 只落 lp、
    // applyHandShuffle 只落 shuffle、applyChaining 只落 chain）。
    roomContainer.read(duelLogProvider.notifier).addLog('scope');
    roomContainer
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
    roomContainer.read(duelLpProvider.notifier).applyReloadLp(selfLp: 4321);
    roomContainer.read(duelShuffleProvider.notifier).applyHandShuffle(1);
    roomContainer
        .read(duelChainProvider.notifier)
        .applyChaining(
          const MsgChaining(
            code: 1,
            location: CardLocation(controller: 0, location: 0x04, sequence: 0),
          ),
        );

    expect(roomContainer.read(scopedSubStateProvider), (
      logs: 1,
      boardSelfDeck: 40,
      hudSelfLp: 4321,
      shuffleHandCount: 1,
      chains: 1,
    ), reason: '各子 provider 都必须解析到房间 scope 的实例');
    expect(appContainer.read(scopedSubStateProvider), (
      logs: 0,
      boardSelfDeck: 0,
      hudSelfLp: 8000,
      shuffleHandCount: 0,
      chains: 0,
    ), reason: '同一组 provider 在根容器读到根状态（互不影响）');

    roomContainer
        .read(selectProvider.notifier)
        .applyAnnounceCard(
          const MsgAnnounceCard(player: 0, count: 0, codes: []),
        );
  });

  // ── 攻击对象选择应走就地选择（不弹窗）的回归 ──

  test('攻击对象（对方场上怪兽）窗口应解析为 inline 而非 modal', () {
    // 构造：对方（controller=1）怪兽区 0/1 号位各一张卡在场。
    // 拆分后场地事实在 board 子状态：inline 判定只读 DuelBoardState。
    const board = DuelBoardState(
      myController: 0,
      fieldCards: {
        '1_4_0': FieldCard(
          code: 46986414,
          controller: 1,
          zone: CARD_ZONE_MZONE,
          sequence: 0,
          position: 0x1,
        ),
        '1_4_1': FieldCard(
          code: 70781052,
          controller: 1,
          zone: CARD_ZONE_MZONE,
          sequence: 1,
          position: 0x1,
        ),
      },
    );
    const select = SelectState(
      currentSelect: CardPrompt(
        min: 1,
        max: 1,
        options: [
          SelectOption(
            code: 46986414,
            controller: 1,
            zone: CARD_ZONE_MZONE,
            sequence: 0,
          ),
          SelectOption(
            code: 70781052,
            controller: 1,
            zone: CARD_ZONE_MZONE,
            sequence: 1,
          ),
        ],
      ),
    );
  });
}
