import 'package:deck_editor3/src/deck_square/deck_detail_page.dart';
import 'package:deck_editor3/src/deck_square/deck_square_page.dart';
import 'package:deck_editor3/src/deck_square/square_controller.dart';
import 'package:deck_editor3/src/deck_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resource_data/deck_info.dart';

class _FakeSquareController extends SquareController {
  _FakeSquareController(this.initial);

  final SquareState initial;
  String? submittedKeyword;
  SquareSort? submittedSort;

  @override
  SquareState build() => initial;

  @override
  Future<void> refresh({String? keyword, SquareSort? sort}) async {
    submittedKeyword = keyword;
    submittedSort = sort;
  }

  @override
  Future<void> loadMore() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('卡组市场按设计展示 4×2 卡片并保留搜索排序交互', (tester) async {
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
    expect(find.text('共 8 副卡组 · 下拉刷新 / 滚动加载更多'), findsOneWidget);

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
    expect(controller.submittedKeyword, '青眼');

    await tester.tap(find.byKey(const Key('deck-square-sort-like')));
    await tester.pump();
    expect(controller.submittedSort, SquareSort.like);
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
          home: DeckDetailPage(deckId: 'blue-eyes', initialDeck: deck),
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
}
