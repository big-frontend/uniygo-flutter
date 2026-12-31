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

HistoricalDeck _deck408(String title, String name) => HistoricalDeck(
  category: HistoricalDeckCategory.environment408,
  fileName: '2026-10-24_$title',
  group: EnvironmentDeckGroup.values.firstWhere(
    (g) => title.startsWith(g.label),
  ),
  deck: DeckInfo(deckName: name, isBuiltin: true),
);

HistoricalDeck _medal(int year, HistoricalDeckRank rank, String player) {
  const category = HistoricalDeckCategory.champion;
  final fileName = '${year}_WCS_${rank.code}_${player.replaceAll(' ', '_')}';
  return HistoricalDeck(
    category: category,
    fileName: fileName,
    deck: DeckInfo(
      deckName: historicalDeckName(category, fileName),
      isBuiltin: true,
    ),
    rank: rank,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpContent(
    WidgetTester tester,
    List<HistoricalDeck> decks, {
    bool showGroups = false,
    bool showCharacters = false,
    bool showRanks = false,
  }) => tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 844,
            height: 345,
            child: DeckDesignCanvas(
              child: HistoricalDecksContent(
                decks: decks,
                showGroups: showGroups,
                showCharacters: showCharacters,
                showRanks: showRanks,
              ),
            ),
          ),
        ),
      ),
    ),
  );

  testWidgets('角色卡组只有三个环境标签，默认 408，切换不混入其他环境', (tester) async {
    await tester.binding.setSurfaceSize(const Size(844, 390));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpContent(tester, [
      for (final env in HistoricalDeck.characterEnvironments)
        HistoricalDeck(
          category: HistoricalDeckCategory.character,
          fileName: '${env.label}_游戏',
          deck: DeckInfo(deckName: '${env.label} · 游戏', isBuiltin: true),
        ),
    ], showCharacters: true);
    expect(find.textContaining('全部'), findsNothing);
    expect(find.text('408 环境 · 游戏'), findsOneWidget);
    for (final env in ['1103', '1209', '408']) {
      await tester.tap(find.text('$env 环境'));
      await tester.pump();
      expect(find.text('$env 环境 · 游戏'), findsOneWidget);
      expect(find.textContaining(' · 游戏'), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('408 环境卡组按子分组筛选并支持搜索', (tester) async {
    await tester.binding.setSurfaceSize(const Size(844, 390));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpContent(tester, [
      _deck408('人气卡组_入门预组_不死族', '人气卡组 · 入门预组 · 不死族'),
      _deck408('人气卡组_比赛预组_混沌', '人气卡组 · 比赛预组 · 混沌'),
      _deck408('经典卡组_混沌beat', '经典卡组 · 混沌beat'),
      _deck408('竞技卡组_帝王', '竞技卡组 · 帝王'),
    ], showGroups: true);

    expect(find.text('全部  4'), findsOneWidget);
    expect(find.text('人气卡组  2'), findsOneWidget);
    expect(find.text('经典卡组  1'), findsOneWidget);
    expect(find.text('竞技卡组  1'), findsOneWidget);
    expect(find.text('竞技卡组 · 帝王'), findsOneWidget);

    // 切到经典分组：只剩经典卡组。
    await tester.tap(find.text('经典卡组  1'));
    await tester.pump();
    expect(find.text('经典卡组 · 混沌beat'), findsOneWidget);
    expect(find.text('竞技卡组 · 帝王'), findsNothing);
    expect(find.text('人气卡组 · 比赛预组 · 混沌'), findsNothing);

    // 分组内搜索。
    await tester.enterText(
      find.byKey(const Key('historical-deck-search')),
      '混沌',
    );
    await tester.pump();
    expect(find.text('经典卡组 · 混沌beat'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('historical-deck-search')),
      '帝王',
    );
    await tester.pump();
    expect(
      find.byKey(const ValueKey('empty-historical-decks')),
      findsOneWidget,
    );
    expect(find.text('未找到匹配的卡组'), findsOneWidget);
    await tester.tap(find.text('查看全部'));
    await tester.pump();
    expect(find.text('竞技卡组 · 帝王'), findsOneWidget);
  });

  testWidgets('历年冠亚季军卡组显示名次筛选并支持搜索', (tester) async {
    await tester.binding.setSurfaceSize(const Size(844, 390));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpContent(tester, [
      _champion(2003),
      _champion(2025),
    ], showRanks: true);

    expect(find.text('2003 世界冠军'), findsOneWidget);
    expect(find.text('2025 世界冠军'), findsOneWidget);
    expect(find.text('全部  2'), findsOneWidget);
    expect(find.text('冠军  2'), findsOneWidget);
    expect(find.text('亚军  0'), findsOneWidget);
    expect(find.text('季军  0'), findsOneWidget);
    expect(find.text('人气卡组  0'), findsNothing);

    await tester.enterText(
      find.byKey(const Key('historical-deck-search')),
      '2025',
    );
    await tester.pump();
    expect(find.text('2025 世界冠军'), findsOneWidget);
    expect(find.text('2003 世界冠军'), findsNothing);
  });

  testWidgets('历年冠亚季军卡组可按冠军、亚军、季军筛选', (tester) async {
    await tester.binding.setSurfaceSize(const Size(844, 390));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpContent(tester, [
      _champion(2003),
      _medal(2024, HistoricalDeckRank.runnerUp, 'Mark Solis'),
      _medal(2024, HistoricalDeckRank.third, 'Yuto Kondo'),
      _medal(2024, HistoricalDeckRank.third, 'Jose Santiago Torres'),
    ], showRanks: true);

    expect(find.text('全部  4'), findsOneWidget);
    expect(find.text('冠军  1'), findsOneWidget);
    expect(find.text('亚军  1'), findsOneWidget);
    expect(find.text('季军  2'), findsOneWidget);

    await tester.tap(find.text('亚军  1'));
    await tester.pump();
    expect(find.text('2024 世界亚军 · Mark Solis'), findsOneWidget);
    expect(find.text('2003 世界冠军'), findsNothing);
    expect(find.text('2024 世界季军 · Yuto Kondo'), findsNothing);

    await tester.tap(find.text('季军  2'));
    await tester.pump();
    expect(find.text('2024 世界季军 · Yuto Kondo'), findsOneWidget);
    expect(find.text('2024 世界季军 · Jose Santiago Torres'), findsOneWidget);
    expect(find.text('2024 世界亚军 · Mark Solis'), findsNothing);
  });

  testWidgets('冠军、亚军、季军角标颜色各不相同', (tester) async {
    await tester.binding.setSurfaceSize(const Size(844, 390));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpContent(tester, [
      _champion(2003),
      _medal(2024, HistoricalDeckRank.runnerUp, 'Mark Solis'),
      _medal(2024, HistoricalDeckRank.third, 'Yuto Kondo'),
    ], showRanks: true);

    Color badgeColor(String label) =>
        tester.widget<Text>(find.text(label)).style!.color!;
    final champion = badgeColor('冠军');
    final runnerUp = badgeColor('亚军');
    final third = badgeColor('季军');
    expect(champion, DeckCenterTheme.gold);
    expect(runnerUp, DeckCenterTheme.silver);
    expect(third, DeckCenterTheme.bronze);
    expect({champion, runnerUp, third}, hasLength(3));
  });

  test('冠亚季军归档按文件名生成名次展示名与角标', () {
    const category = HistoricalDeckCategory.champion;
    expect(historicalDeckName(category, '2003_WCS'), '2003 世界冠军');
    expect(
      historicalDeckName(category, '2024_WCS_1st_Zion_Arnold'),
      '2024 世界冠军 · Zion Arnold',
    );
    expect(
      historicalDeckName(category, '2024_WCS_2nd_Mark_Solis'),
      '2024 世界亚军 · Mark Solis',
    );
    expect(
      historicalDeckName(category, '2024_WCS_3rd_Yuto_Kondo'),
      '2024 世界季军 · Yuto Kondo',
    );
    expect(
      HistoricalDeckRank.fromFileName('2003_WCS'),
      HistoricalDeckRank.champion,
    );
    expect(
      HistoricalDeckRank.fromFileName('2025_WCS_2nd_Tom_Kleinegräber'),
      HistoricalDeckRank.runnerUp,
    );
    expect(
      HistoricalDeckRank.fromFileName('2025_WCS_3rd_Roselle_Thorkildsen'),
      HistoricalDeckRank.third,
    );
    final medal = HistoricalDeck(
      category: category,
      fileName: '2024_WCS_2nd_Mark_Solis',
      deck: DeckInfo(deckName: '2024 世界亚军 · Mark Solis', isBuiltin: true),
      rank: HistoricalDeckRank.runnerUp,
    );
    expect(medal.badge, '亚军');
    expect(medal.readOnlyLabel, '冠亚季军卡组 · 只读');
  });

  testWidgets('历史卡组无收录时展示空态', (tester) async {
    await tester.binding.setSurfaceSize(const Size(844, 390));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpContent(tester, []);
    expect(
      find.byKey(const ValueKey('empty-historical-decks')),
      findsOneWidget,
    );
    expect(find.text('暂无历史卡组'), findsOneWidget);
  });

  testWidgets('点击历史卡组打开只读详情并显示来源', (tester) async {
    await tester.binding.setSurfaceSize(const Size(844, 390));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpContent(tester, [_champion(2003)]);

    await tester.tap(find.byKey(const ValueKey('historical-deck-card')));
    await tester.pumpAndSettle();
    expect(find.byType(DeckDetailDialog), findsOneWidget);
    expect(find.text('冠亚季军卡组 · 只读'), findsOneWidget);
    expect(find.text('2003 世界冠军'), findsWidgets);
    expect(find.byKey(const Key('deck-detail-save-local')), findsOneWidget);

    await tester.tap(find.byKey(const Key('deck-detail-back')));
    await tester.pumpAndSettle();
    expect(find.byType(DeckDetailDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('资源清单加载历年冠亚季军和三个环境的分组卡组', () async {
    final decks = await HistoricalDeckArchive.load();
    final champion = decks
        .where((d) => d.category == HistoricalDeckCategory.champion)
        .toList();
    final environment = decks
        .where((d) => d.category == HistoricalDeckCategory.environment408)
        .toList();

    expect(champion, hasLength(47));
    expect(environment, hasLength(113));
    for (final env in HistoricalDeck.characterEnvironments) {
      final roles = decks.where((d) => d.characterEnvironment == env);
      final early = env == HistoricalDeckCategory.environment408;
      expect(roles, hasLength(early ? 19 : 28));
      expect(roles.any((d) => d.name.contains('不动游星')), !early);
      for (final name in [
        '武藤游戏',
        '海马濑人',
        '城之内克也',
        '真崎杏子',
        '本田广人',
        '貘良了',
        '伊西丝',
        '马利克',
        '贝卡斯',
        '游城十代',
        '万丈目准',
        '丸藤亮',
        '爱德',
        '丸藤翔',
        '天上院明日香',
        '三泽大地',
        '约翰',
        '尤贝尔',
        '库洛诺斯',
        if (!early) ...[
          '不动游星',
          '杰克·阿特拉斯',
          '乌鸦·霍根',
          '十六夜秋',
          '龙亚',
          '龙可',
          '鬼柳京介',
          '布鲁诺',
          'Z-ONE',
        ],
      ]) {
        final role = roles.singleWhere((d) => d.name.contains(name));
        expect(role.deck.mainCount, 40);
        expect(role.deck.extraCount, lessThanOrEqualTo(15));
      }
    }
    for (final category in [
      HistoricalDeckCategory.environment1103,
      HistoricalDeckCategory.environment1209,
    ]) {
      final archive = decks.where((d) => d.category == category);
      for (final group in EnvironmentDeckGroup.values) {
        final decksInGroup = archive.where((d) => d.group == group);
        final minimum =
            category == HistoricalDeckCategory.environment1103 ||
                group == EnvironmentDeckGroup.competitive
            ? 9
            : 7;
        expect(decksInGroup.length, greaterThanOrEqualTo(minimum));
        expect(
          decksInGroup.every((d) => d.name.startsWith('${group.label} · ')),
          isTrue,
        );
      }
      expect(archive.map((d) => d.name).toSet(), hasLength(archive.length));
      for (final item in archive) {
        expect(item.deck.mainCount, inInclusiveRange(40, 60));
        expect(item.deck.extraCount, inInclusiveRange(1, 15));
        expect(item.deck.sideCount, inInclusiveRange(0, 15));
      }
      expect(archive.any((d) => d.deck.sideCount == 15), isTrue);
    }
    expect(champion.first.name, '2003 世界冠军');
    expect(champion.last.name, '2026 世界季军 · Tsang Hin Fung');
    expect(champion.first.deck.mainCount, 41);
    expect(champion.first.deck.sideCount, 15);
    final wang2019 = champion.firstWhere(
      (d) => d.fileName == '2019_WCS_2nd_Wang_Chia_Ching',
    );
    expect(wang2019.deck.mainCount, 42);
    expect(wang2019.deck.extraCount, 15);
    expect(wang2019.deck.sideCount, 15);
    expect(champion.first.readOnlyLabel, '冠亚季军卡组 · 只读');
    expect(champion.first.badge, '冠军');
    expect(
      champion.where((d) => d.rank == HistoricalDeckRank.champion),
      hasLength(21),
    );
    expect(
      champion.where((d) => d.rank == HistoricalDeckRank.runnerUp),
      hasLength(12),
    );
    expect(
      champion.where((d) => d.rank == HistoricalDeckRank.third),
      hasLength(14),
    );
    expect(
      champion.map((d) => d.name),
      containsAll([
        '2007 世界亚军 · Mattia Sarpa',
        '2014 世界季军 · Oliver Tomajko',
        '2015 世界亚军 · Galileo Mauricio De Obaldia Soza',
        '2016 世界亚军 · Erik Godwin Christensen',
        '2017 世界亚军 · Shen-Fei Milton Chua',
        '2018 世界季军 · Francesco Simoncelli',
        '2019 世界季军 · Angel Fernando Ovalle',
        '2023 世界亚军 · Juan Mateo Augusto Renteria Pastor',
        '2023 世界季军 · Jeremy Mitchell',
        '2024 世界亚军 · Mark Solis',
        '2024 世界季军 · Yuto Kondo',
        '2024 世界季军 · Jose Santiago Torres',
        '2025 世界亚军 · Tom Kleinegräber',
        '2025 世界季军 · Roselle Thorkildsen',
        '2026 世界冠军',
        '2026 世界亚军 · Josh Kelly',
        '2026 世界季军 · Logan Johnson',
        '2026 世界季军 · Tsang Hin Fung',
      ]),
    );
    expect(
      environment.map((d) => d.name),
      containsAll([
        '人气卡组 · 入门预组 · 不死族',
        '人气卡组 · 比赛预组 · 混沌',
        '经典卡组 · 50零件(99强) ハデスさん',
        '竞技卡组 · 帝王',
      ]),
    );
    expect(environment.every((d) => d.group != null), isTrue);
    expect(
      environment.where((d) => d.group == EnvironmentDeckGroup.popular),
      hasLength(13),
    );
    expect(
      environment.where((d) => d.group == EnvironmentDeckGroup.classic),
      hasLength(93),
    );
    expect(
      environment.where((d) => d.group == EnvironmentDeckGroup.competitive),
      hasLength(7),
    );
    expect(environment.first.readOnlyLabel, '408 环境 · 只读');
    expect(environment.every((d) => d.deck.mainCount > 0), isTrue);
  });
}
