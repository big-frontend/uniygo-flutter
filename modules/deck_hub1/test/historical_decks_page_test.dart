import 'package:deck_hub1/src/deck_theme.dart';
import 'package:deck_hub1/src/historical/historical_deck.dart';
import 'package:deck_hub1/src/historical/historical_decks_page.dart';
import 'package:deck_hub1/src/widgets/deck_detail_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resource_data/deck_info.dart';

HistoricalDeck _champion(int year) => HistoricalDeck(
  category: HistoricalDeckCategory.champion,
  fileName: '${year}_WCS',
  deck: DeckInfo(deckName: '$year 世界冠军', isBuiltin: true),
);

HistoricalDeck _environment(String fileName, String name) => HistoricalDeck(
  category: HistoricalDeckCategory.environment408,
  fileName: fileName,
  deck: DeckInfo(deckName: name, isBuiltin: true),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpContent(WidgetTester tester, List<HistoricalDeck> decks) =>
      tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 844,
                height: 345,
                child: DeckDesignCanvas(
                  child: HistoricalDecksContent(decks: decks),
                ),
              ),
            ),
          ),
        ),
      );

  testWidgets('历代卡组按目录筛选并支持搜索', (tester) async {
    await tester.binding.setSurfaceSize(const Size(844, 390));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpContent(tester, [
      _champion(2003),
      _champion(2025),
      _environment('2026-10-14_入门预组_不死族', '入门预组 · 不死族'),
      _environment('2026-10-14_比赛预组_混沌', '比赛预组 · 混沌'),
    ]);

    expect(find.text('全部  4'), findsOneWidget);
    expect(find.text('冠军卡组  2'), findsOneWidget);
    expect(find.text('408 环境  2'), findsOneWidget);
    expect(find.text('2003 世界冠军'), findsOneWidget);

    await tester.tap(find.text('冠军卡组  2'));
    await tester.pump();
    expect(find.text('2003 世界冠军'), findsOneWidget);
    expect(find.text('2025 世界冠军'), findsOneWidget);
    expect(find.text('入门预组 · 不死族'), findsNothing);

    await tester.enterText(
      find.byKey(const Key('historical-deck-search')),
      '2025',
    );
    await tester.pump();
    expect(find.text('2025 世界冠军'), findsOneWidget);
    expect(find.text('2003 世界冠军'), findsNothing);

    await tester.enterText(
      find.byKey(const Key('historical-deck-search')),
      '混沌',
    );
    await tester.pump();
    expect(
      find.byKey(const ValueKey('empty-historical-decks')),
      findsOneWidget,
    );
    expect(find.text('未找到匹配的卡组'), findsOneWidget);
    await tester.tap(find.text('查看全部'));
    await tester.pump();
    expect(find.text('比赛预组 · 混沌'), findsOneWidget);
  });

  testWidgets('历代卡组无收录时展示空态', (tester) async {
    await tester.binding.setSurfaceSize(const Size(844, 390));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpContent(tester, []);
    expect(
      find.byKey(const ValueKey('empty-historical-decks')),
      findsOneWidget,
    );
    expect(find.text('暂无历代卡组'), findsOneWidget);
  });

  testWidgets('点击历代卡组打开只读详情并显示来源', (tester) async {
    await tester.binding.setSurfaceSize(const Size(844, 390));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpContent(tester, [_champion(2003)]);

    await tester.tap(find.byKey(const ValueKey('historical-deck-card')));
    await tester.pumpAndSettle();
    expect(find.byType(DeckDetailDialog), findsOneWidget);
    expect(find.text('冠军卡组 · 只读'), findsOneWidget);
    expect(find.text('2003 世界冠军'), findsWidgets);
    expect(find.byKey(const Key('deck-detail-save-local')), findsOneWidget);

    await tester.tap(find.byKey(const Key('deck-detail-back')));
    await tester.pumpAndSettle();
    expect(find.byType(DeckDetailDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('资源清单加载历年冠军卡组与 408 环境卡组', () async {
    final decks = await HistoricalDeckArchive.load();
    final champion = decks
        .where((d) => d.category == HistoricalDeckCategory.champion)
        .toList();
    final environment = decks
        .where((d) => d.category == HistoricalDeckCategory.environment408)
        .toList();

    expect(champion, hasLength(20));
    expect(environment, hasLength(13));
    expect(champion.first.name, '2003 世界冠军');
    expect(champion.last.name, '2025 世界冠军');
    expect(champion.first.deck.mainCount, 41);
    expect(champion.first.deck.sideCount, 15);
    expect(champion.first.readOnlyLabel, '冠军卡组 · 只读');
    expect(
      environment.map((d) => d.name),
      containsAll(['入门预组 · 不死族', '比赛预组 · 混沌', '比赛预组 · 零件']),
    );
    expect(environment.first.readOnlyLabel, '408 环境 · 只读');
    expect(environment.every((d) => d.deck.mainCount > 0), isTrue);
  });
}
