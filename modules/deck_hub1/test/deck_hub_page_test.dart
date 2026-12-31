import 'package:deck_hub1/src/deck_hub_page.dart';
import 'package:deck_hub1/src/deck_theme.dart';
import 'package:deck_hub1/src/widgets/deck_detail_page.dart';
import 'package:deck_hub1/src/my_decks/my_decks_page.dart';
import 'package:flutter/gestures.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resource_data/deck_info.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> setLandscape(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(844, 390));
    addTearDown(() => tester.binding.setSurfaceSize(null));
  }

  testWidgets('本地与云卡组共用拖动顺序并持久保存', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await setLandscape(tester);
    Widget page() => ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: MyDecksContent(
            cloudDecks: const [MdPro3DeckInfo(deckId: '42', name: 'Cloud')],
            decks: [
              DeckInfo(deckName: 'A'),
              DeckInfo(deckName: 'B'),
            ],
          ),
        ),
      ),
    );
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    final source = find.byWidgetPredicate(
      (w) => w is LongPressDraggable<String> && w.data == 'A',
    );
    final target = find.byWidgetPredicate(
      (w) => w is LongPressDraggable<String> && w.data == 'B',
    );
    final destination = tester.getCenter(target);
    final gesture = await tester.startGesture(tester.getCenter(source));
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.moveTo(destination);
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(
      (await SharedPreferences.getInstance()).getStringList(
        'decks.local.display_order',
      ),
      ['B', 'A', 'cloud:42'],
    );
    final cloud = find.byWidgetPredicate(
      (w) => w is LongPressDraggable<String> && w.data == 'cloud:42',
    );
    final drag = await tester.startGesture(tester.getCenter(cloud));
    await tester.pump(const Duration(milliseconds: 600));
    await drag.moveTo(tester.getCenter(target));
    await tester.pump();
    await drag.up();
    await tester.pumpAndSettle();
    expect(
      (await SharedPreferences.getInstance()).getStringList(
        'decks.local.display_order',
      ),
      ['cloud:42', 'B', 'A'],
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('B')).dx,
      lessThan(tester.getTopLeft(find.text('A')).dx),
    );
  });

  testWidgets('独立入口顶栏展示标识、标题、页签和新建按钮', (tester) async {
    await setLandscape(tester);
    var created = false;
    await tester.pumpWidget(
      MaterialApp(
        home: DeckHubPage(
          myDecksPage: const ColoredBox(
            color: Colors.red,
            child: Text('my-body'),
          ),
          marketPage: const ColoredBox(
            color: Colors.blue,
            child: Text('market-body'),
          ),
          championPage: const ColoredBox(
            color: Colors.green,
            child: Text('champion-body'),
          ),
          environment408Page: const ColoredBox(
            color: Colors.orange,
            child: Text('env408-body'),
          ),
          onNewDeck: () => created = true,
        ),
      ),
    );

    expect(find.byKey(const ValueKey('deck-hub-header')), findsOneWidget);
    expect(find.byIcon(Icons.style_rounded), findsOneWidget);
    expect(find.text('卡组中心'), findsOneWidget);
    expect(find.text('我的卡组'), findsOneWidget);
    expect(find.text('卡组市场'), findsOneWidget);
    expect(find.text('历年冠亚季军'), findsOneWidget);
    expect(find.text('角色卡组'), findsOneWidget);
    for (final env in ['408', '1103', '1209']) {
      expect(find.text('$env环境'), findsOneWidget);
    }
    expect(find.byTooltip('新建卡组'), findsOneWidget);
    expect(find.text('新建卡组'), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const ValueKey('deck-hub-header'))).height,
      inInclusiveRange(48, 64),
    );

    await tester.tap(find.byKey(const ValueKey('new-deck-button')));
    expect(created, isTrue);
  });

  testWidgets('默认我的卡组且可切换到市场再返回', (tester) async {
    await setLandscape(tester);
    await tester.pumpWidget(
      const MaterialApp(
        home: DeckHubPage(
          myDecksPage: Center(child: Text('my-body')),
          marketPage: Center(child: Text('market-body')),
        ),
      ),
    );

    expect(find.text('my-body').hitTestable(), findsOneWidget);
    expect(find.text('market-body').hitTestable(), findsNothing);
    await tester.tap(find.byKey(const ValueKey('deck-market-tab')));
    await tester.pump();
    expect(find.text('market-body').hitTestable(), findsOneWidget);
    expect(find.text('my-body').hitTestable(), findsNothing);
    await tester.tap(find.byKey(const ValueKey('my-decks-tab')));
    await tester.pump();
    expect(find.text('my-body').hitTestable(), findsOneWidget);
  });

  testWidgets('可切换到历年冠亚季军卡组与 408 环境卡组，新建按钮只在我的卡组出现', (tester) async {
    await setLandscape(tester);
    await tester.pumpWidget(
      const MaterialApp(
        home: DeckHubPage(
          myDecksPage: Center(child: Text('my-body')),
          marketPage: Center(child: Text('market-body')),
          championPage: Center(child: Text('champion-body')),
          environment408Page: Center(child: Text('env408-body')),
          environment1103Page: Center(child: Text('env1103-body')),
          environment1209Page: Center(child: Text('env1209-body')),
          characterPage: Center(child: Text('character-body')),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('deck-champion-tab')));
    await tester.pump();
    expect(find.text('champion-body').hitTestable(), findsOneWidget);
    expect(find.text('my-body').hitTestable(), findsNothing);
    expect(find.byKey(const ValueKey('new-deck-button')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('deck-env408-tab')));
    await tester.pump();
    expect(find.text('env408-body').hitTestable(), findsOneWidget);
    expect(find.text('champion-body').hitTestable(), findsNothing);
    for (final env in ['1103', '1209']) {
      await tester.tap(find.byKey(ValueKey('deck-env$env-tab')));
      await tester.pump();
      expect(find.text('env$env-body').hitTestable(), findsOneWidget);
    }

    await tester.tap(find.byKey(const ValueKey('deck-character-tab')));
    await tester.pump();
    expect(find.text('character-body').hitTestable(), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('deck-market-tab')));
    await tester.pump();
    expect(find.text('market-body').hitTestable(), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('my-decks-tab')));
    await tester.pump();
    expect(find.text('my-body').hitTestable(), findsOneWidget);
    expect(find.byKey(const ValueKey('new-deck-button')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('横屏网格支持按来源筛选及搜索', (tester) async {
    await setLandscape(tester);
    final decks = <DeckInfo>[
      DeckInfo(deckName: '青眼白龙'),
      DeckInfo(deckName: '英雄'),
      DeckInfo(deckName: '黑魔术'),
      DeckInfo(deckName: 'Sample A', isBuiltin: true),
      DeckInfo(deckName: 'Sample B', isBuiltin: true),
      DeckInfo(deckName: 'Sample C', isBuiltin: true),
    ];
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 844,
              height: 345,
              child: DeckDesignCanvas(child: MyDecksContent(decks: decks)),
            ),
          ),
        ),
      ),
    );

    expect(find.text('本地卡组  3'), findsOneWidget);
    expect(find.text('云卡组  0'), findsOneWidget);
    expect(find.text('内置  3'), findsOneWidget);
    final user = find.byKey(const ValueKey('user-deck-row'));
    final samples = find.byKey(const ValueKey('builtin-deck-card'));
    expect(user, findsNWidgets(3));
    expect(samples, findsNWidgets(3));
    expect(
      tester.getTopLeft(user.first).dy,
      tester.getTopLeft(samples.first).dy,
    );
    expect(
      tester.getTopLeft(samples.at(1)).dy,
      greaterThan(tester.getTopLeft(user.first).dy),
    );
    await tester.tap(find.text('内置  3'));
    await tester.pump();
    expect(user, findsNothing);
    await tester.enterText(
      find.byKey(const Key('local-deck-search')),
      'sample b',
    );
    await tester.pump();
    expect(samples, findsOneWidget);
    expect(find.text('Sample B'), findsOneWidget);
  });

  testWidgets('我的卡组区分本地、云卡组与内置卡组', (tester) async {
    await setLandscape(tester);
    final decks = <DeckInfo>[
      DeckInfo(deckName: '本地英雄'),
      DeckInfo(deckName: '内置新手', isBuiltin: true),
    ];
    const cloud = <MdPro3DeckInfo>[
      MdPro3DeckInfo(
        deckId: 'c1',
        name: '云端白森',
        mainDeck: [DeckCard(code: 1, count: 3)],
      ),
      MdPro3DeckInfo(deckId: 'c2', name: '云端俱舍', isPublic: false),
    ];
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 844,
              height: 345,
              child: DeckDesignCanvas(
                child: MyDecksContent(
                  decks: decks,
                  cloudDecks: cloud,
                  loggedIn: true,
                ),
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('全部  4'), findsOneWidget);
    expect(find.text('本地卡组  1'), findsOneWidget);
    expect(find.text('云卡组  2'), findsOneWidget);
    expect(find.text('内置  1'), findsOneWidget);
    final cloudRows = find.byKey(const ValueKey('cloud-deck-row'));
    expect(cloudRows, findsNWidgets(2));
    expect(find.byKey(const ValueKey('user-deck-row')), findsOneWidget);
    expect(find.byKey(const ValueKey('builtin-deck-card')), findsOneWidget);
    expect(find.text('云'), findsOneWidget);
    expect(find.text('云 · 私密'), findsOneWidget);

    await tester.tap(find.text('云卡组  2'));
    await tester.pump();
    expect(cloudRows, findsNWidgets(2));
    expect(find.byKey(const ValueKey('user-deck-row')), findsNothing);
    expect(find.byKey(const ValueKey('builtin-deck-card')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('cloud-deck-menu-c1')));
    await tester.pumpAndSettle();
    expect(find.text('编辑'), findsOneWidget);
    expect(find.text('设为私密'), findsOneWidget);
    expect(find.text('复制到本地'), findsOneWidget);
    expect(find.text('删除云端卡组'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('local-deck-search')), '俱舍');
    await tester.pump();
    expect(cloudRows, findsOneWidget);
    expect(find.text('云端俱舍'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('无卡组时展示空态和导入入口', (tester) async {
    await setLandscape(tester);
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: MyDecksContent(decks: [], onImport: _noop),
          ),
        ),
      ),
    );

    expect(find.byKey(const ValueKey('empty-decks')), findsOneWidget);
    expect(find.text('暂无卡组'), findsOneWidget);
    expect(find.byKey(const ValueKey('empty-import-ydk')), findsOneWidget);
  });

  testWidgets('卡组网格支持滚轮与鼠标拖动', (tester) async {
    await setLandscape(tester);
    final decks = <DeckInfo>[
      for (var i = 0; i < 20; i++)
        DeckInfo(deckName: 'Sample $i', isBuiltin: true),
    ];
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 844,
              height: 345,
              child: DeckDesignCanvas(child: MyDecksContent(decks: decks)),
            ),
          ),
        ),
      ),
    );

    final list = find.byType(CustomScrollView);
    final scrollable = tester.state<ScrollableState>(
      find.descendant(of: list, matching: find.byType(Scrollable)).first,
    );
    expect(scrollable.position.maxScrollExtent, greaterThan(0));

    await tester.drag(
      list,
      const Offset(0, -200),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(scrollable.position.pixels, greaterThan(0));

    scrollable.position.jumpTo(0);
    await tester.pump();
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: tester.getCenter(list),
        scrollDelta: const Offset(0, 2000),
      ),
    );
    await tester.pumpAndSettle();
    expect(scrollable.position.pixels, scrollable.position.maxScrollExtent);
    expect(tester.takeException(), isNull);
  });

  testWidgets('从窄屏拉到桌面并折回时，导航、网格与搜索随可用宽度变化', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final decks = List.generate(
      30,
      (i) => DeckInfo(deckName: 'Deck $i', isBuiltin: true),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: DeckHubPage(
          myDecksPage: MyDecksContent(decks: decks, onImport: _noop),
          marketPage: const Text('market-body'),
        ),
      ),
    );
    await tester.enterText(find.byKey(const Key('local-deck-search')), 'Deck');
    for (final size in [
      const Size(320, 640),
      const Size(390, 844),
      const Size(600, 800),
      const Size(800, 360),
      const Size(844, 390),
      const Size(932, 430),
      const Size(1024, 768),
      const Size(1080, 810),
      const Size(1180, 820),
      const Size(1280, 800),
      const Size(1366, 650),
      const Size(1440, 900),
      const Size(2560, 1080),
      const Size(3840, 1600),
      const Size(360, 740),
    ]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$size');
      expect(find.text('Deck'), findsOneWidget);
      final bar = tester.getRect(find.byKey(const Key('deck-hub-header')));
      final rail = find.byKey(const Key('deck-hub-rail'));
      if (size.width >= 760 && size.height >= 500) {
        final rect = tester.getRect(rail);
        expect(rect.topLeft, Offset.zero);
        expect(rect.height, size.height);
        expect(rect.width, size.width < 1280 ? 80 : inInclusiveRange(180, 220));
        expect(bar.left, rect.right);
      } else {
        expect(rail, findsNothing);
        expect(bar.left, 0);
      }
      expect(bar.right, size.width);
      final tiles = find.byKey(const Key('builtin-deck-card'));
      final first = tester.getRect(tiles.first);
      expect(first.width, inInclusiveRange(150, 320));
      if (size.width == 390) {
        expect(tester.getTopLeft(tiles.at(1)).dy, first.top);
        expect(tester.getTopLeft(tiles.at(2)).dy, greaterThan(first.top));
      }
      if (size.width >= 2560) {
        expect(first.left, bar.left + 24);
        final row = tiles
            .evaluate()
            .map((element) => tester.getRect(find.byWidget(element.widget)))
            .takeWhile((tile) => tile.top == first.top)
            .last;
        expect(row.right, closeTo(size.width - 24, .01));
      }
      if (size.width == 1440) {
        expect(tester.getTopLeft(tiles.at(4)).dy, first.top);
      }
    }
  });

  testWidgets('侧栏跨列表、详情和市场导航，切回后保留原搜索', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    await tester.pumpWidget(
      MaterialApp(
        home: DeckHubPage(
          myDecksPage: MyDecksContent(
            decks: [DeckInfo(deckName: '英雄', isBuiltin: true)],
          ),
          marketPage: const Center(child: Text('市场内容')),
        ),
      ),
    );
    final rail = find.byKey(const Key('deck-hub-rail'));
    final search = find.byKey(const Key('local-deck-search'));
    await tester.enterText(search, '英');
    await tester.pump();
    await tester.tap(find.byKey(const Key('builtin-deck-card')));
    await tester.pumpAndSettle();
    expect(tester.getSize(rail).width, 80);
    final inspector = find.byKey(const Key('deck-detail-inspector'));
    expect(inspector, findsOneWidget);
    await tester.binding.setSurfaceSize(const Size(844, 390));
    await tester.pumpAndSettle();
    expect(rail, findsNothing);
    expect(inspector, findsNothing);
    expect(
      find.byKey(const Key('deck-detail-back')).hitTestable(),
      findsOneWidget,
    );
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    await tester.pumpAndSettle();
    expect(inspector, findsNothing);
    await tester.tap(find.byKey(const Key('deck-market-tab')));
    await tester.pumpAndSettle();
    expect(find.text('市场内容').hitTestable(), findsOneWidget);
    await tester.tap(find.byKey(const Key('my-decks-tab')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(search).controller!.text, '英');
    expect(tester.takeException(), isNull);
  });

  test('内置详情保留三区卡表和数量', () {
    final deck = DeckInfo(
      deckName: '内置英雄',
      isBuiltin: true,
      mainDeck: const [DeckCard(code: 1, count: 3)],
      extraDeck: const [DeckCard(code: 2, count: 2)],
      sideDeck: const [DeckCard(code: 3)],
    );
    final page = DeckDetailDialog.local(deck: deck);
    expect(page.initialDeck!.name, deck.deckName);
    expect(page.initialDeck!.mainCount, 3);
    expect(page.initialDeck!.extraCount, 2);
    expect(page.initialDeck!.sideCount, 1);
    expect(page.initialDeck!.allCodes, {1, 2, 3});
    expect(deck.isBuiltin, isTrue);
  });

  testWidgets('内置卡片点击查看只读详情，复制入口独立工作', (tester) async {
    await setLandscape(tester);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: MyDecksContent(
              decks: [DeckInfo(deckName: '内置英雄', isBuiltin: true)],
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('复制为自建卡组'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.byType(DeckDetailDialog), findsNothing);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('builtin-deck-card')));
    await tester.pumpAndSettle();
    expect(find.byType(DeckDetailDialog), findsOneWidget);
    expect(find.text('内置卡组 · 只读'), findsOneWidget);
    expect(find.byKey(const Key('deck-detail-main-grid')), findsOneWidget);
    expect(find.byKey(const Key('deck-detail-extra-grid')), findsOneWidget);
    expect(find.byKey(const Key('deck-detail-side-grid')), findsOneWidget);
    expect(find.byKey(const Key('deck-detail-like')), findsNothing);
    expect(find.text('赞 0'), findsNothing);
    expect(find.byKey(const Key('deck-detail-copy-ydk')), findsOneWidget);
    expect(find.byKey(const Key('deck-detail-save-local')), findsOneWidget);
    await tester.tap(find.byKey(const Key('deck-detail-back')));
    await tester.pumpAndSettle();
    expect(find.byType(DeckDetailDialog), findsNothing);
    expect(find.text('内置英雄'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

void _noop() {}
