import 'package:deck_hub1/src/widgets/deck_detail_page.dart';
import 'package:deck_hub1/src/deck_square/deck_card_grid.dart';
import 'package:deck_hub1/src/deck_square/deck_square_page.dart';
import 'package:deck_hub1/src/deck_square/square_controller.dart';
import 'package:deck_hub1/src/deck_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resource_data/deck_info.dart';
import 'package:resource_data/ygo_card_deck_exception.dart';
import 'package:deck_hub1/src/deck_square/square_error_message.dart';
import 'package:biz/widgets/card_image.dart';

class _FakeSquareController extends SquareController {
  _FakeSquareController(this.initial);

  final SquareState initial;
  String? _submittedKeyword;
  SquareSort? _submittedSort;
  int _refreshCalls = 0;

  @override
  SquareState build() => initial;

  @override
  Future<void> refresh({String? keyword, SquareSort? sort}) async {
    _refreshCalls++;
    _submittedKeyword = keyword;
    _submittedSort = sort;
  }

  @override
  Future<void> loadMore() async {}
}

class _FallbackSquareController extends _FakeSquareController {
  _FallbackSquareController(super.initial);

  @override
  Future<int?> fetchFallbackCoverCode(String deckId) async =>
      deckId == 'empty' ? 12345678 : null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('额外卡组可用鼠标滚轮和拖动查看末尾卡片，保留完整卡片高度', (tester) async {
    final cards = List.generate(15, (i) => DeckCard(code: 100 + i));
    int? tapped;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 382,
              height: 74,
              child: DeckCardGrid(
                cards: cards,
                cardWidth: 64 * 59 / 86,
                gap: 6,
                padding: const EdgeInsets.only(bottom: 10),
                onCardTap: (code) => tapped = code,
              ),
            ),
          ),
        ),
      ),
    );
    final grid = find.byType(GridView);
    final scrollable = tester.state<ScrollableState>(
      find.descendant(of: grid, matching: find.byType(Scrollable)),
    );
    expect(
      tester.getSize(find.byKey(const Key('deck-detail-card-100'))).height,
      64,
    );
    expect(scrollable.position.maxScrollExtent, greaterThan(0));
    await tester.drag(
      grid,
      const Offset(-160, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(scrollable.position.pixels, greaterThan(0));
    scrollable.position.jumpTo(0);
    await tester.pump();
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: tester.getCenter(grid),
        scrollDelta: const Offset(0, 1000),
      ),
    );
    await tester.pumpAndSettle();
    expect(scrollable.position.pixels, scrollable.position.maxScrollExtent);
    final last = find.byKey(const Key('deck-detail-card-114'));
    expect(last.hitTestable(), findsOneWidget);
    final viewport = tester.getRect(grid);
    final lastRect = tester.getRect(last);
    expect(lastRect.left, greaterThanOrEqualTo(viewport.left));
    expect(lastRect.right, lessThanOrEqualTo(viewport.right));
    await tester.tap(last);
    expect(tapped, 114);
    await tester.drag(grid, const Offset(250, 0));
    await tester.pumpAndSettle();
    expect(
      scrollable.position.pixels,
      lessThan(scrollable.position.maxScrollExtent),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('详情三区提供可见滚动条并支持鼠标拖动', (tester) async {
    await tester.binding.setSurfaceSize(const Size(844, 390));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: DeckDetailDialog(
            deckId: 'empty',
            initialDeck: MdPro3DeckInfo(deckId: 'empty'),
          ),
        ),
      ),
    );
    final grid = find.byKey(const Key('deck-detail-extra-grid'));
    expect(
      find.descendant(of: grid, matching: find.byType(Scrollbar)),
      findsOneWidget,
    );
    final main = tester.getRect(find.byKey(const Key('deck-detail-main-grid')));
    final extra = tester.getRect(grid);
    expect(main.height, greaterThanOrEqualTo(144));
    expect(extra.height, greaterThanOrEqualTo(74));
    expect(extra.bottom, lessThanOrEqualTo(390));
  });

  testWidgets('只读卡表按分区放大，保留同名数量并按行点选', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(630, 766));
    int? tapped;
    final deck = MdPro3DeckInfo(
      deckId: 'mixed',
      mainDeck: List.generate(
        31,
        (i) => DeckCard(code: i + 1, count: i == 0 ? 3 : 1),
      ),
      extraDeck: List.generate(14, (i) => DeckCard(code: 101 + i)),
      sideDeck: List.generate(6, (i) => DeckCard(code: 201 + i)),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DeckDetailZones(
            deck: deck,
            selectedCode: 1,
            onCardTap: (code) => tapped = code,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Rect card(int code) =>
        tester.getRect(find.byKey(Key('deck-detail-card-$code')));
    expect(find.text('主卡组  33'), findsOneWidget);
    expect(find.text('×3'), findsOneWidget);
    expect(card(1).width, greaterThan(card(101).width));
    expect(card(201).width, greaterThan(card(101).width));
    expect(card(2).top, card(1).top);
    expect(card(2).left, greaterThan(card(1).right));
    final main = tester.getRect(find.byKey(const Key('deck-detail-main-grid')));
    expect(main.bottom - card(31).bottom, inInclusiveRange(0, 12));
    for (final code in [31, 114, 206]) {
      await tester.tap(find.byKey(Key('deck-detail-card-$code')));
      expect(tapped, code);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('手机横屏详情先排满整行，避免右侧大片空白', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(812, 300));
    final deck = MdPro3DeckInfo(
      deckId: 'grouped',
      mainDeck: List.generate(28, (i) => DeckCard(code: i + 1)),
      extraDeck: List.generate(14, (i) => DeckCard(code: i + 101)),
      sideDeck: List.generate(13, (i) => DeckCard(code: i + 201)),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DeckDetailZones(deck: deck, onCardTap: (_) {}),
        ),
      ),
    );
    final grid = find.byKey(const Key('deck-detail-main-grid'));
    final area = tester.getRect(grid);
    final firstRow = [
      for (var code = 1; code <= 28; code++)
        tester.getRect(find.byKey(Key('deck-detail-card-$code'))),
    ];
    final last = firstRow
        .takeWhile((card) => card.top == firstRow.first.top)
        .last;
    expect(area.right - last.right, inInclusiveRange(0, last.width));
    expect(firstRow.last.bottom, lessThanOrEqualTo(area.bottom));
  });

  testWidgets('详情满编 60 + 15 + 15 在常用可用区域内无需滚动', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final deck = MdPro3DeckInfo(
      deckId: 'full',
      mainDeck: List.generate(60, (i) => DeckCard(code: i + 1)),
      extraDeck: List.generate(15, (i) => DeckCard(code: 101 + i)),
      sideDeck: List.generate(15, (i) => DeckCard(code: 201 + i)),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DeckDetailZones(deck: deck, onCardTap: (_) {}),
        ),
      ),
    );
    // 扣除标题、统计、侧栏和卡片说明后的实用区域。
    for (final size in [
      const Size(812, 290),
      const Size(896, 630),
      const Size(840, 505),
      const Size(958, 764),
      const Size(1350, 940),
    ]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$size');
      for (final (zone, code) in [
        ('main', 60),
        ('extra', 115),
        ('side', 215),
      ]) {
        final grid = find.byKey(Key('deck-detail-$zone-grid'));
        final scroll = tester.state<ScrollableState>(
          find.descendant(of: grid, matching: find.byType(Scrollable)),
        );
        expect(
          scroll.position.maxScrollExtent,
          closeTo(0, .01),
          reason: '$zone $size',
        );
        final viewport = tester.getRect(grid);
        final last = find.byKey(Key('deck-detail-card-$code'));
        expect(last.hitTestable(), findsOneWidget, reason: '$zone $size');
        final rect = tester.getRect(last);
        expect(rect.right, lessThanOrEqualTo(viewport.right + .01));
        expect(rect.bottom, lessThanOrEqualTo(viewport.bottom + .01));
        expect(rect.height / rect.width, closeTo(86 / 59, .001));
      }
    }
  });

  testWidgets('连接失败显示可读提示，隐藏底层异常并可重试', (tester) async {
    await tester.binding.setSurfaceSize(const Size(844, 390));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = _FakeSquareController(
      SquareState(
        error: squareErrorMessage(
          const YgoCardDeckException(
            type: YgoCardDeckErrorType.networkError,
            message: 'Connection refused https://zgai.tech:38443',
          ),
        ),
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [squareControllerProvider.overrideWith(() => controller)],
        child: const MaterialApp(home: Scaffold(body: DeckSquarePage())),
      ),
    );
    expect(find.text('暂时无法连接卡组市场，请检查网络后重试。'), findsOneWidget);
    expect(find.textContaining('Connection refused'), findsNothing);
    await tester.tap(find.text('重试'));
    await tester.pump();
    expect(controller._refreshCalls, 1);
    expect(tester.takeException(), isNull);
  });

  test('网络、超时和服务端错误保留不同的用户提示', () {
    for (final type in [
      YgoCardDeckErrorType.timeout,
      YgoCardDeckErrorType.serverError,
    ]) {
      final message = squareErrorMessage(
        YgoCardDeckException(type: type, message: 'internal'),
      );
      expect(
        message,
        contains(type == YgoCardDeckErrorType.timeout ? '超时' : '服务暂时不可用'),
      );
      expect(message, isNot(contains('internal')));
    }
  });

  testWidgets('卡组市场横屏每行展示四张卡组并保留搜索排序交互', (tester) async {
    await tester.binding.setSurfaceSize(const Size(844, 346));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final decks = List.generate(
      8,
      (index) => DeckSummary(
        deckId: 'deck-$index',
        name: '测试卡组 $index',
        contributor: '贡献者 $index',
        likeCount: 100 + index,
        rank: 10 + index,
      ),
    );
    final controller = _FakeSquareController(
      SquareState(decks: decks, page: 1, total: 8),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [squareControllerProvider.overrideWith(() => controller)],
        child: const MaterialApp(home: Scaffold(body: DeckSquarePage())),
      ),
    );

    expect(find.byKey(const Key('deck-square-search')), findsOneWidget);
    expect(find.byKey(const Key('deck-square-grid')), findsOneWidget);
    expect(find.text('共 8 副'), findsOneWidget);

    final firstRowY = tester
        .getTopLeft(find.byKey(const Key('deck-square-card-deck-0')))
        .dy;
    final secondRowY = tester
        .getTopLeft(find.byKey(const Key('deck-square-card-deck-4')))
        .dy;
    expect(secondRowY, greaterThan(firstRowY));
    final firstX = tester
        .getTopLeft(find.byKey(const Key('deck-square-card-deck-0')))
        .dx;
    final fourthX = tester
        .getTopLeft(find.byKey(const Key('deck-square-card-deck-3')))
        .dx;
    expect(fourthX, greaterThan(firstX));

    await tester.enterText(find.byKey(const Key('deck-square-search')), ' 青眼 ');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    expect(controller._submittedKeyword, '青眼');

    await tester.tap(find.byKey(const Key('deck-square-sort-like')));
    await tester.pump();
    expect(controller._submittedSort, SquareSort.like);
  });

  testWidgets('卡组详情使用独立画布并展示完整操作与三区网格', (tester) async {
    await tester.binding.setSurfaceSize(const Size(844, 390));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const deck = MdPro3DeckInfo(
      deckId: 'blue-eyes',
      name: '青眼白龙 · 混沌龙',
      contributor: '混沌龙博士',
      likeCount: 328,
      rank: 12,
    );

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: DeckDetailDialog(deckId: 'blue-eyes', initialDeck: deck),
        ),
      ),
    );

    expect(find.byType(DeckDesignCanvas), findsOneWidget);
    expect(find.text('青眼白龙 · 混沌龙'), findsOneWidget);
    expect(find.text('贡献者  混沌龙博士'), findsOneWidget);
    expect(find.text('赞 328'), findsOneWidget);
    expect(find.text('天梯 #12'), findsOneWidget);
    expect(find.byKey(const Key('deck-detail-like')), findsOneWidget);
    expect(find.byKey(const Key('deck-detail-copy-ydk')), findsOneWidget);
    expect(find.byKey(const Key('deck-detail-save-local')), findsOneWidget);
    expect(find.byKey(const Key('deck-detail-stats')), findsOneWidget);
    expect(find.byKey(const Key('deck-detail-main-grid')), findsOneWidget);
    expect(find.byKey(const Key('deck-detail-extra-grid')), findsOneWidget);
    expect(find.byKey(const Key('deck-detail-side-grid')), findsOneWidget);
  });

  testWidgets('窄屏详情上下排列，展开后两区并排', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(320, 640));
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: DeckDetailDialog(
            deckId: 'long',
            initialDeck: MdPro3DeckInfo(
              deckId: 'long',
              name: '超长标题用于验证窄屏的标题栏与操作区域不会互相覆盖',
              contributor: '测试贡献者',
              rank: 100,
            ),
          ),
        ),
      ),
    );
    final extra = find.byKey(const Key('deck-detail-extra-grid'));
    final side = find.byKey(const Key('deck-detail-side-grid'));
    expect(
      tester.getTopLeft(side).dy,
      greaterThan(tester.getBottomLeft(extra).dy),
    );
    expect(tester.takeException(), isNull);
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(side).dy, tester.getTopLeft(extra).dy);
    expect(
      tester.getTopLeft(side).dx,
      greaterThan(tester.getTopRight(extra).dx),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('堆叠封面按 1 至 4 展示不同卡图，兼容单封面和空封面', (tester) async {
    await tester.binding.setSurfaceSize(const Size(844, 346));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = _FakeSquareController(
      const SquareState(
        decks: [
          DeckSummary(deckId: 'stack', coverCodes: [11, 22, 33, 44, 55]),
          DeckSummary(deckId: 'single', coverCode: 66),
          DeckSummary(deckId: 'empty'),
        ],
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [squareControllerProvider.overrideWith(() => controller)],
        child: const MaterialApp(home: Scaffold(body: DeckSquarePage())),
      ),
    );
    List<int> covers(String id) => tester
        .widgetList<CardImage>(
          find.descendant(
            of: find.byKey(Key('deck-square-card-$id')),
            matching: find.byType(CardImage),
          ),
        )
        .map((image) => image.code)
        .toList();
    // Stack 从后往前绘制，第一张封面最后绘制。
    expect(covers('stack'), [44, 33, 22, 11]);
    expect(covers('single'), [66]);
    expect(covers('empty'), isEmpty);
    expect(
      find.descendant(
        of: find.byKey(const Key('deck-square-card-empty')),
        matching: find.byKey(const Key('deck-cover-placeholder')),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('无封面卡组拉详情取主卡组首卡兜底，失败保持卡背占位', (tester) async {
    await tester.binding.setSurfaceSize(const Size(844, 346));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = _FallbackSquareController(
      const SquareState(
        decks: [
          DeckSummary(deckId: 'empty'),
          DeckSummary(deckId: 'missing'),
          DeckSummary(deckId: 'covered', coverCode: 89631139),
        ],
        enableCoverFallback: true,
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [squareControllerProvider.overrideWith(() => controller)],
        child: const MaterialApp(home: Scaffold(body: DeckSquarePage())),
      ),
    );
    await tester.pumpAndSettle();

    final emptyTile = find.byKey(const Key('deck-square-card-empty'));
    final fallbackImages = tester
        .widgetList<CardImage>(
          find.descendant(of: emptyTile, matching: find.byType(CardImage)),
        )
        .map((image) => image.code)
        .toList();
    expect(fallbackImages, [12345678]);
    expect(
      find.descendant(
        of: find.byKey(const Key('deck-square-card-missing')),
        matching: find.byKey(const Key('deck-cover-placeholder')),
      ),
      findsOneWidget,
    );
    expect(
      tester
          .widgetList<CardImage>(
            find.descendant(
              of: find.byKey(const Key('deck-square-card-covered')),
              matching: find.byType(CardImage),
            ),
          )
          .map((image) => image.code),
      [89631139],
    );
    expect(tester.takeException(), isNull);
  });
}
