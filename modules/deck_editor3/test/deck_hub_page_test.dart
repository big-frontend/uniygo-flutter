import 'package:deck_editor3/src/deck_hub_page.dart';
import 'package:deck_editor3/src/widgets/deck_detail_page.dart';
import 'package:deck_editor3/src/my_decks/my_decks_page.dart';
import 'package:flutter/gestures.dart';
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

  testWidgets('顶栏展示返回、标题、页签和新建按钮', (tester) async {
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
          onNewDeck: () => created = true,
        ),
      ),
    );

    expect(find.byKey(const ValueKey('deck-hub-header')), findsOneWidget);
    expect(find.byKey(const ValueKey('deck-hub-back')), findsOneWidget);
    expect(find.text('卡组中心'), findsNothing);
    expect(find.text('我的卡组'), findsOneWidget);
    expect(find.text('卡组市场'), findsOneWidget);
    expect(find.byTooltip('新建卡组'), findsOneWidget);
    expect(find.text('新建卡组'), findsNothing);
    expect(
      tester.getSize(find.byKey(const ValueKey('deck-hub-header'))).height,
      45,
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

  testWidgets('自建卡组三行且内置卡组为横向三卡', (tester) async {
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
              child: MyDecksContent(decks: decks),
            ),
          ),
        ),
      ),
    );

    expect(find.text('自建卡组  3'), findsOneWidget);
    expect(find.text('内置示例  3'), findsOneWidget);
    expect(find.byKey(const ValueKey('user-deck-row')), findsNWidgets(3));
    expect(find.byKey(const ValueKey('builtin-deck-card')), findsNWidgets(3));
    expect(
      tester.getSize(find.byKey(const ValueKey('user-deck-row')).first),
      const Size(796, 44),
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('builtin-deck-card')).first),
      const Size(252, 80),
    );
    final list = tester.widget<ListView>(
      find.byKey(const ValueKey('builtin-decks-list')),
    );
    expect(list.scrollDirection, Axis.horizontal);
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
    expect(find.text('点击右下角新建卡组，或导入 YDK'), findsOneWidget);
    expect(find.byKey(const ValueKey('empty-import-ydk')), findsOneWidget);
  });

  testWidgets('内置卡组横向列表支持滚轮横向滚动与鼠标拖动', (tester) async {
    await setLandscape(tester);
    final decks = <DeckInfo>[
      for (var i = 0; i < 8; i++)
        DeckInfo(deckName: 'Sample $i', isBuiltin: true),
    ];
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 844,
              height: 345,
              child: MyDecksContent(decks: decks),
            ),
          ),
        ),
      ),
    );

    final list = find.byKey(const ValueKey('builtin-decks-list'));
    final scrollable = tester.state<ScrollableState>(
      find.descendant(of: list, matching: find.byType(Scrollable)),
    );
    expect(scrollable.position.maxScrollExtent, greaterThan(0));

    await tester.drag(
      list,
      const Offset(-200, 0),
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

    await tester.tap(find.text('复制为自建卡组'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.byType(DeckDetailDialog), findsNothing);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('内置英雄'));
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
