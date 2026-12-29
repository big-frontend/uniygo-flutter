import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/duel/chat/duel_chat_provider.dart';
import 'package:biz/duel/states/duel_chat_state.dart';
import 'package:biz/duel/states/duel_room_state.dart';
import 'package:biz/route.dart';
import 'package:biz/service_providers.dart';
import 'package:biz/widgets/ai/ai_bots.dart';
import 'package:biz/ygo_data_service.dart';
import 'package:biz/ygo_sound_service.dart';
import 'package:biz/widgets/qr_code_view.dart';
import 'package:duel_room1/lobby/lobby_page.dart';
import 'package:duel_room1/lobby/widgets/deck_selector.dart';
import 'package:duel_room1/lobby/widgets/room_info_panel.dart';
import 'package:duel_room1/lobby/widgets/playerslot.dart';
import 'package:duelink/duelink.dart' hide CardInfo;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:resource_data/ygo_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 空卡片服务：布局测试不会真正加载卡图。
class _FakeCardService implements ICardService {
  @override
  dynamic envType;

  @override
  Future<Uint8List> getCardImage(int code) async => Uint8List(0);

  @override
  String getCardImageUrl(int code) => '';

  @override
  Future<CardInfo?> getCard(int code) async => null;

  @override
  Future<List<CardInfo>> searchCards(String keyword) async => [];

  @override
  Future<List<CardInfo>> searchCombined({
    String? query,
    int? cardType,
    int? attribute,
    int? race,
    int maxResults = 100,
  }) async => [];
}

class _FakeDeckService extends IDeckService {
  @override
  Future<List<DeckInfo>> loadDeckList() async => [];
}

class _FakeBanlistService extends IBanlistService {
  @override
  LfTable? getLfTable(int hash) => null;
}

YgoDataService get _fakeDataService => YgoDataService(
  cardService: _FakeCardService(),
  deckService: _FakeDeckService(),
  banlistService: _FakeBanlistService(),
);

class _FakeDuelRoomNotifier extends DuelRoomNotifier {
  _FakeDuelRoomNotifier(this._state, {this.kicked});

  final DuelRoomState _state;
  final List<int>? kicked;

  @override
  DuelRoomState build() => _state;

  @override
  Future<void> loadDecks() async {}

  @override
  Future<({ResolvedDeck? deck, String? error})> selectDeck(String? name) async {
    return (deck: null, error: null);
  }

  @override
  Future<String?> toggleReady() async => null;

  @override
  Future<String?> confirmSiding() async => null;

  @override
  LfTable? getLfTable(int hash) => null;

  @override
  void kickPlayer(int pos) => kicked?.add(pos);
}

class _FakeChatNotifier extends DuelChatNotifier {
  final sent = <String>[];

  @override
  DuelChatState build() => const DuelChatState();

  @override
  void sendChat(String text) => sent.add(text);
}

Future<List<AiBotInfo>> _fakeBots() async => const [
  AiBotInfo(
    name: '测试角色',
    deck: 'Blue-Eyes',
    label: '青眼',
    main: [89631139, 89631139, 46986414],
    extra: [38517737],
  ),
  AiBotInfo(name: '另一角色', deck: 'Exosister', label: '驱魔姐妹', main: [16889317]),
];

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Widget buildSubject({
    VoidCallback? onOpenSettings,
    DuelRoomState? snapshot,
    LobbyPage? page,
    DuelChatNotifier? chatNotifier,
    List<int>? kicked,
  }) {
    YgoSoundService.enabled = false;
    addTearDown(() => YgoSoundService.enabled = true);

    final state =
        snapshot ??
        DuelRoomState(
          stage: RoomInLobby(
            selfType: PlayerType.player1,
            isHost: true,
            options: const RoomOptions(),
          ),
          selfType: PlayerType.player1,
          isHost: true,
          players: const [
            PlayerInfo(name: 'Player1', pos: 0, ready: false, host: true),
          ],
          observerCount: 0,
          availableDecks: const [],
          selectedDeckName: null,
        );

    return ProviderScope(
      overrides: [
        duelRoomProvider.overrideWith(
          () => _FakeDuelRoomNotifier(state, kicked: kicked),
        ),
        duelChatProvider.overrideWith(
          () => chatNotifier ?? _FakeChatNotifier(),
        ),
        dataServiceProvider.overrideWith((ref) => _fakeDataService),
        ygoSoundServiceProvider.overrideWith((ref) => YgoSoundService()),
      ],
      child: MaterialApp.router(
        routerConfig: GoRouter(
          initialLocation: '/',
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => Scaffold(
                body: SizedBox.expand(child: page ?? const LobbyPage()),
              ),
            ),
            GoRoute(
              path: Routes.settings,
              builder: (_, _) {
                onOpenSettings?.call();
                return const Scaffold(body: Text('settings-route'));
              },
            ),
          ],
        ),
      ),
    );
  }

  void setSize(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  testWidgets('卡组不合规不在大厅内展开错误，点击状态进入编辑', (tester) async {
    setSize(tester, const Size(844, 390));
    var edited = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DeckSelector(
            decks: [DeckInfo(deckName: '电子龙')],
            selectedDeckName: '电子龙',
            selfType: PlayerType.player1,
            onSelectDeck: (_) {},
            onEditDeck: () => edited = true,
            invalidationResult: const ['禁卡：电子龙 超出数量', '主卡组 39 张'],
            invalidationCardCount: 3,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('卡组不合规（3 张卡）'), findsOneWidget);
    expect(find.textContaining('禁卡：电子龙'), findsNothing);
    expect(find.textContaining('主卡组 39 张'), findsNothing);
    await tester.tap(find.text('卡组不合规（3 张卡）'));
    expect(edited, isTrue);
  });

  testWidgets('玩家/观战行尾有全局设置入口，点击打开设置弹窗', (tester) async {
    var opened = false;
    setSize(tester, const Size(1280, 800));
    await tester.pumpWidget(buildSubject(onOpenSettings: () => opened = true));
    await tester.pump();

    final button = find.byKey(const ValueKey('waiting-settings'));
    expect(button, findsOneWidget);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(opened, isTrue);
    expect(find.text('settings-route'), findsOneWidget);
  });

  testWidgets('邀请好友入口打开二维码弹层，支持复制房间号和分享链接', (tester) async {
    setSize(tester, const Size(1280, 800));
    await tester.pumpWidget(
      buildSubject(
        page: const LobbyPage(
          roomId: 'ABCDEF',
          serverHost: 's1.ygo233.com',
          serverPort: 233,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('waiting-invite')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('invite-dialog')), findsOneWidget);
    expect(find.text('邀请好友'), findsOneWidget);
    expect(find.byType(QrCodeView), findsOneWidget);
    expect(find.byKey(const ValueKey('invite-copy-room')), findsOneWidget);
    expect(find.byKey(const ValueKey('invite-copy-link')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('invite-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('invite-dialog')), findsNothing);
  });

  testWidgets('人机房间显示添加 AI，选择随机 AI 发送 /ai；可打开房间聊天发送消息', (tester) async {
    setSize(tester, const Size(1280, 800));
    final chat = _FakeChatNotifier();
    await tester.pumpWidget(
      buildSubject(
        page: LobbyPage(
          roomId: 'AI 人机对战',
          isAiRoom: true,
          serverHost: 's1.ygo233.com',
          serverPort: 233,
          aiBotsLoader: _fakeBots,
        ),
        chatNotifier: chat,
      ),
    );
    await tester.pump();

    // 进入 AI 房自动发送随机 /ai。
    expect(chat.sent, ['/ai']);
    expect(
      tester.getCenter(find.text('添加 AI')).dy,
      closeTo(tester.getCenter(find.text('准备')).dy, 1),
    );
    expect(
      tester.getCenter(find.byTooltip('设置')).dx,
      greaterThan(tester.getCenter(find.text('准备')).dx),
    );
    await tester.tap(find.byKey(const ValueKey('waiting-call-ai')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ai-deck-picker')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('ai-picker-random')));
    await tester.pumpAndSettle();
    expect(chat.sent, ['/ai', '/ai']);

    await tester.tap(find.byKey(const ValueKey('waiting-chat')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('lobby-chat-dialog')), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('lobby-chat-input')),
      '你好',
    );
    await tester.tap(find.byKey(const ValueKey('lobby-chat-send')));
    await tester.pump();
    expect(chat.sent, ['/ai', '/ai', '你好']);
    await tester.tap(find.byKey(const ValueKey('lobby-chat-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('lobby-chat-dialog')), findsNothing);
  });

  testWidgets('选择指定 AI 卡组时先移除当前 AI，再发送 /ai <卡组>', (tester) async {
    setSize(tester, const Size(1280, 800));
    final chat = _FakeChatNotifier();
    final kicked = <int>[];
    const state = DuelRoomState(
      stage: RoomInLobby(
        selfType: PlayerType.player1,
        isHost: true,
        options: RoomOptions(),
      ),
      selfType: PlayerType.player1,
      isHost: true,
      players: [
        PlayerInfo(name: 'Player1', pos: 0, ready: false, host: true),
        PlayerInfo(name: '梦前菜菜', pos: 1, ready: true),
      ],
    );
    await tester.pumpWidget(
      buildSubject(
        snapshot: state,
        kicked: kicked,
        page: LobbyPage(
          roomId: 'AI 人机对战',
          isAiRoom: true,
          aiBotsLoader: _fakeBots,
        ),
        chatNotifier: chat,
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('waiting-call-ai')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('ai-picker-search')),
      'Blue-Eyes',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ai-bot-call-Blue-Eyes')));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(kicked, [1]);
    expect(chat.sent, ['/ai', '/ai Blue-Eyes']);
  });

  testWidgets('可查看 AI 卡组详情并直接呼叫该 AI', (tester) async {
    setSize(tester, const Size(1280, 800));
    final chat = _FakeChatNotifier();
    await tester.pumpWidget(
      buildSubject(
        page: LobbyPage(
          roomId: 'AI 人机对战',
          isAiRoom: true,
          aiBotsLoader: _fakeBots,
        ),
        chatNotifier: chat,
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('waiting-call-ai')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('ai-picker-search')),
      'Blue-Eyes',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ai-bot-view-Blue-Eyes')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ai-deck-preview')), findsOneWidget);
    expect(find.textContaining('主卡'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('ai-preview-call')));
    await tester.pumpAndSettle();
    expect(chat.sent, ['/ai', '/ai Blue-Eyes']);
  });

  group('LobbyPage 自适应布局', () {
    testWidgets('桌面大窗比手机横屏使用更大的标题与内容密度', (tester) async {
      setSize(tester, const Size(1600, 900));
      await tester.pumpWidget(buildSubject());
      await tester.pump();
      final desktopTitle = tester
          .widget<Text>(find.text('决斗准备'))
          .style!
          .fontSize!;
      final desktopWidth = tester
          .getSize(find.byKey(const ValueKey('lobby-layout')))
          .width;

      setSize(tester, const Size(844, 390));
      await tester.pumpWidget(buildSubject());
      await tester.pumpAndSettle();
      final phoneTitle = tester
          .widget<Text>(find.text('决斗准备'))
          .style!
          .fontSize!;
      final phoneWidth = tester
          .getSize(find.byKey(const ValueKey('lobby-layout')))
          .width;

      expect(desktopTitle, greaterThan(phoneTitle));
      expect(desktopWidth, greaterThan(phoneWidth));
      // 检查最终屏幕坐标，避免把设计画布宽度当成设备宽度。
      final panel = tester.renderObject<RenderBox>(
        find.byKey(const ValueKey('lobby-layout')),
      );
      final left = panel.localToGlobal(Offset.zero).dx;
      final right = panel.localToGlobal(Offset(panel.size.width, 0)).dx;
      expect(left, closeTo(844 - right, .01));
      expect(right - left, greaterThan(800));
      expect(phoneTitle * 390 / 500, greaterThanOrEqualTo(15));
    });

    testWidgets('宽屏分栏且内容铺满安全区', (tester) async {
      setSize(tester, const Size(1600, 900));
      await tester.pumpWidget(buildSubject());
      await tester.pump();

      final content = find.byKey(const ValueKey('lobby-layout'));
      expect(
        tester.getSize(content).width,
        closeTo(1600 - 2 * 40 * (900 / 1080), 0.01),
      );
      expect(
        tester.getTopLeft(find.byType(RoomInfoPanel)).dx,
        greaterThan(tester.getTopRight(find.byType(PlayerSlot).last).dx),
      );
      expect(find.text('等待加入'), findsOneWidget);
    });

    testWidgets('窄屏双打可查看四个座位和长规则，准备操作固定', (tester) async {
      setSize(tester, const Size(360, 560));
      await tester.pumpWidget(
        buildSubject(
          snapshot: DuelRoomState(
            stage: const RoomInLobby(
              selfType: PlayerType.player3,
              isHost: false,
              options: RoomOptions(mode: RoomMode.tag),
            ),
            selfType: PlayerType.player3,
            roomId: 'ABCDEF',
            roomName: '很长的自定义决斗房间名称',
            players: const [
              PlayerInfo(name: 'Player1', host: true),
              PlayerInfo(name: '决斗者的昵称比卡片长很多很多', pos: 2, ready: true),
            ],
            availableDecks: [DeckInfo(deckName: '星空')],
            selectedDeckName: '星空',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PlayerSlot), findsNWidgets(4));
      expect(find.text('取消准备'), findsOneWidget);
      expect(find.text('邀请码  ABCDEF'), findsNothing);
      expect(find.byTooltip('邀请好友'), findsOneWidget);
      expect(
        tester.getCenter(find.byTooltip('邀请好友')).dy,
        tester.getCenter(find.byTooltip('设置')).dy,
      );
      final button = find.byKey(const ValueKey('waiting-room-ready'));
      final before = tester.getCenter(button);
      await tester.ensureVisible(find.text('双打模式 · OCG'));
      await tester.pumpAndSettle();
      expect(tester.getCenter(button), before);
      expect(button.hitTestable(), findsOneWidget);
    });

    testWidgets('观战身份只展示加入对战入口', (tester) async {
      setSize(tester, const Size(812, 375));
      await tester.pumpWidget(
        buildSubject(
          snapshot: const DuelRoomState(
            stage: RoomInLobby(
              selfType: PlayerType.observer,
              isHost: false,
              options: RoomOptions(),
            ),
            selfType: PlayerType.observer,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('加入对战').hitTestable(), findsOneWidget);
      expect(find.text('出战卡组'), findsNothing);
      expect(find.text('准备'), findsNothing);
    });

    for (final size in const [
      Size(667, 320),
      Size(844, 390),
      Size(1180, 820),
      Size(1024, 576),
      Size(1920, 1080),
    ]) {
      testWidgets('人机等待室 $size 单屏操作区互不遮挡', (tester) async {
        setSize(tester, size);
        await tester.pumpWidget(
          buildSubject(
            page: const LobbyPage(roomId: 'AI 人机对战', isAiRoom: true),
          ),
        );
        await tester.pumpAndSettle();
        final ready = find.byKey(const ValueKey('waiting-room-ready'));
        final ai = find.byKey(const ValueKey('waiting-call-ai'));
        final invite = find.byKey(const ValueKey('waiting-invite'));
        final settings = find.byKey(const ValueKey('waiting-settings'));
        for (final item in [
          ai,
          ready,
          invite,
          settings,
          find.byKey(const ValueKey('waiting-chat')),
        ]) {
          expect(item.hitTestable(), findsOneWidget);
        }
        expect(tester.getRect(ai).right, lessThan(tester.getRect(ready).left));
        expect(
          tester.getRect(ready).right,
          lessThan(tester.getRect(invite).left),
        );
        expect(
          tester.getCenter(settings).dy,
          closeTo(tester.getCenter(ready).dy, 1),
        );
        expect(tester.getCenter(settings).dx, greaterThan(size.width * .85));
        expect(tester.getCenter(settings).dy, greaterThan(size.height * .8));
        expect(find.byType(SingleChildScrollView), findsNothing);
      });
    }

    testWidgets('控制条和内容均不滚动', (tester) async {
      setSize(tester, const Size(1280, 800));
      await tester.pumpWidget(buildSubject());
      await tester.pump();

      final controlsScrollable = find.ancestor(
        of: find.byKey(const ValueKey('waiting-room-controls')),
        matching: find.byType(Scrollable),
      );
      final contentScrollable = find.ancestor(
        of: find.byKey(const ValueKey('waiting-room-content')),
        matching: find.byType(Scrollable),
      );
      expect(contentScrollable, findsNothing);
      expect(controlsScrollable, findsNothing);
    });
  });
}
