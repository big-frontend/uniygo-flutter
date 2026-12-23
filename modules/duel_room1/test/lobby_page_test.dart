import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/duel/chat/duel_chat_provider.dart';
import 'package:biz/duel/states/duel_chat_state.dart';
import 'package:biz/duel/states/duel_room_state.dart';
import 'package:biz/route.dart';
import 'package:biz/service_providers.dart';
import 'package:biz/ygo_data_service.dart';
import 'package:biz/ygo_sound_service.dart';
import 'package:biz/widgets/qr_code_view.dart';
import 'package:duel_room1/lobby/lobby_page.dart';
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
  _FakeDuelRoomNotifier(this._state);

  final DuelRoomState _state;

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
}

class _FakeChatNotifier extends DuelChatNotifier {
  final sent = <String>[];

  @override
  DuelChatState build() => const DuelChatState();

  @override
  void sendChat(String text) => sent.add(text);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Widget buildSubject({
    VoidCallback? onOpenSettings,
    DuelRoomState? snapshot,
    LobbyPage? page,
    DuelChatNotifier? chatNotifier,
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
        duelRoomProvider.overrideWith(() => _FakeDuelRoomNotifier(state)),
        if (chatNotifier != null)
          duelChatProvider.overrideWith(() => chatNotifier),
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

  testWidgets('人机房间显示呼叫 AI，发送 /ai；可打开房间聊天发送消息', (tester) async {
    setSize(tester, const Size(1280, 800));
    final chat = _FakeChatNotifier();
    await tester.pumpWidget(
      buildSubject(
        page: const LobbyPage(
          roomId: 'AI 人机对战',
          isAiRoom: true,
          serverHost: 's1.ygo233.com',
          serverPort: 233,
        ),
        chatNotifier: chat,
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('waiting-call-ai')));
    await tester.pump();
    expect(chat.sent, ['/ai']);

    await tester.tap(find.byKey(const ValueKey('waiting-chat')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('lobby-chat-dialog')), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('lobby-chat-input')),
      '你好',
    );
    await tester.tap(find.byKey(const ValueKey('lobby-chat-send')));
    await tester.pump();
    expect(chat.sent, ['/ai', '你好']);
    await tester.tap(find.byKey(const ValueKey('lobby-chat-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('lobby-chat-dialog')), findsNothing);
  });

  group('LobbyPage 自适应布局', () {
    testWidgets('宽屏分栏且页面宽度有上限', (tester) async {
      setSize(tester, const Size(1600, 900));
      await tester.pumpWidget(buildSubject());
      await tester.pump();

      final content = find.byKey(const ValueKey('lobby-layout'));
      expect(tester.getSize(content).width, 984);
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
      expect(find.text('邀请码  ABCDEF'), findsOneWidget);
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

    testWidgets('控制条固定、内容滚动', (tester) async {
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
      expect(contentScrollable, findsOneWidget);
      expect(controlsScrollable, findsNothing);
    });
  });
}
