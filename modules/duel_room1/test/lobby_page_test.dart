import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/duel/states/duel_room_state.dart';
import 'package:biz/route.dart';
import 'package:biz/service_providers.dart';
import 'package:biz/ygo_data_service.dart';
import 'package:biz/ygo_sound_service.dart';
import 'package:duel_room1/lobby/lobby_page.dart';
import 'package:biz/widgets/overlay_panel.dart';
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

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Widget buildSubject({VoidCallback? onOpenSettings}) {
    YgoSoundService.enabled = false;
    addTearDown(() => YgoSoundService.enabled = true);

    final state = DuelRoomState(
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
        dataServiceProvider.overrideWith((ref) => _fakeDataService),
        ygoSoundServiceProvider.overrideWith((ref) => YgoSoundService()),
      ],
      child: MaterialApp.router(
        routerConfig: GoRouter(
          initialLocation: '/',
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) =>
                  const Scaffold(body: SizedBox.expand(child: LobbyPage())),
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

  group('LobbyPage 弹窗几何', () {
    testWidgets('宽屏视口下弹窗宽度有上限，不无限铺开', (tester) async {
      setSize(tester, const Size(1600, 900));
      await tester.pumpWidget(buildSubject());
      await tester.pump();

      final constrainedBox = tester.widget<ConstrainedBox>(
        find
            .ancestor(
              of: find.byType(OverlayPanel),
              matching: find.byType(ConstrainedBox),
            )
            .first,
      );
      expect(constrainedBox.constraints.maxWidth, 560.0);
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
