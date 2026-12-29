import 'package:deck_hub1/src/card_pool/card_pool_env.dart';
import 'package:deck_hub1/src/editor/deck_editor_page.dart';
import 'package:deck_hub1/src/editor/deck_overview.dart';
import 'package:deck_hub1/src/editor/editor_controller.dart';
import 'package:deck_hub1/src/editor/editor_rules.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resource_data/deck_info.dart';

DeckEditState _deck(int main, int extra, int side) => DeckEditState(
  main: List.generate(main, (i) => DeckCard(code: i + 1)),
  extra: List.generate(extra, (i) => DeckCard(code: 101 + i)),
  side: List.generate(side, (i) => DeckCard(code: 201 + i)),
);

class _FullDeck extends EditorController {
  _FullDeck([this.count = 60]);
  final int count;
  @override
  void newDeck() => state = EditorState(deck: _deck(count, 15, 15));
  @override
  Future<void> loadBanlists([CardPoolEnv? environment]) async {}
  @override
  Future<void> search(String keyword) async {}
}

void main() {
  testWidgets('桌面和 Web 满编三区同屏，缩放跨断点不丢卡', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [editorControllerProvider.overrideWith(_FullDeck.new)],
        child: const MaterialApp(home: DeckEditorPage()),
      ),
    );
    await tester.pumpAndSettle();
    final first = find.byKey(const Key('inspect-deck-1'));
    double? previousWidth;
    for (final size in [
      // 浏览器内容区 1280 × 640 扣除工作区左侧 80 的窄导航。
      const Size(1200, 640),
      const Size(1280, 720),
      const Size(1440, 900),
      const Size(1920, 1080),
      const Size(2560, 1440),
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$size');
      final width = tester.getSize(first).width;
      if (previousWidth != null) {
        expect(width, greaterThan(previousWidth), reason: '$size');
      }
      previousWidth = width;
      for (final (zone, code) in [
        ('main', 60),
        ('extra', 115),
        ('side', 215),
      ]) {
        final area = tester.getRect(find.byKey(Key('deck-overview-$zone')));
        final last = find.byKey(Key('inspect-deck-$code'));
        expect(
          tester.getBottomRight(last).dy,
          lessThanOrEqualTo(area.bottom + .01),
          reason: '$zone $size',
        );
        expect(last.hitTestable(), findsOneWidget, reason: '$zone $size');
      }
      expect(find.text('15/15'), findsNWidgets(2));
      expect(find.text('60/60'), findsOneWidget);
    }
    tester.view.physicalSize = const Size(640, 360);
    await tester.pumpAndSettle();
    expect(find.byType(DeckOverview), findsNothing);
    final expand = find.byKey(const Key('deck-editor-expand'));
    await tester.tap(expand);
    await tester.pumpAndSettle();
    expect(find.byType(DeckOverview), findsOneWidget);
    await tester.tap(expand);
    await tester.pumpAndSettle();
    expect(find.byType(DeckOverview), findsNothing);
    await tester.tap(find.byKey(const Key('deck-editor-zone-side')));
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();
    expect(find.byType(DeckOverview), findsOneWidget);
    expect(find.text('加入副卡组'), findsOneWidget);
    expect(find.text('60/60'), findsOneWidget);
    for (final z in DeckZone.values) {
      expect(
        find.byKey(Key('deck-editor-zone-${z.name}')).hitTestable(),
        findsOneWidget,
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('手机横屏展开后同时看到标准卡组 40 + 15 + 15，恢复双栏时保留状态', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(844, 390);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [editorControllerProvider.overrideWith(() => _FullDeck(40))],
        child: const MaterialApp(home: DeckEditorPage()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('deck-editor-search')), '青眼');
    await tester.tap(find.byKey(const Key('deck-editor-zone-side')));
    await tester.pumpAndSettle();
    final expand = find.byKey(const Key('deck-editor-expand'));
    await tester.tap(expand);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('deck-editor-pool')), findsNothing);
    expect(find.text('恢复双栏'), findsOneWidget);
    for (final code in [40, 115, 215]) {
      expect(
        find.byKey(Key('inspect-deck-$code')).hitTestable(),
        findsOneWidget,
        reason: '$code',
      );
    }
    await tester.tap(expand);
    await tester.pumpAndSettle();
    expect(find.text('青眼'), findsOneWidget);
    expect(find.text('加入副卡组'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('桌面按主卡组剩余高度放大卡图，下方两区按各自卡数排版', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    // 1440 × 900 的桌面扣除侧栏、工具栏、卡池和详情后的卡组面板。
    await tester.binding.setSurfaceSize(const Size(630, 766));
    Future<void> render(int side) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: DeckOverview(
              deck: _deck(31, 14, side),
              zone: DeckZone.main,
              onSelect: (_) {},
              cardBuilder: (zone, index, _) => ColoredBox(
                key: Key('${zone.name}-$index'),
                color: Colors.blue,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    Rect rect(String name) => tester.getRect(find.byKey(Key(name)));
    await render(13);
    final main = rect('main-30');
    final extra = rect('extra-13');
    final bottom = rect('deck-overview-main').bottom;
    expect(main.width, greaterThanOrEqualTo(68));
    expect(main.width, greaterThan(extra.width));
    expect(bottom - main.bottom, inInclusiveRange(0, 12));
    expect(extra.bottom, lessThanOrEqualTo(rect('deck-overview-extra').bottom));
    expect(
      rect('side-12').bottom,
      lessThanOrEqualTo(rect('deck-overview-side').bottom),
    );
    await render(6);
    expect(rect('side-5').width, greaterThan(rect('extra-13').width));
    for (final name in ['main-30', 'extra-13', 'side-5']) {
      final card = rect(name);
      expect(card.height / card.width, closeTo(86 / 59, .001));
      expect(find.byKey(Key(name)).hitTestable(), findsOneWidget);
    }
  });

  test('空分区不占用大卡图高度，主卡组可利用腾出的空间', () {
    const size = Size(630, 766);
    final populated = DeckOverviewLayout.fit(size, _deck(31, 14, 13), 1);
    final mainOnly = DeckOverviewLayout.fit(size, _deck(31, 0, 0), 1);
    expect(mainOnly.fits, isTrue);
    expect(mainOnly.mainWidth, greaterThan(populated.mainWidth));
    expect(mainOnly.extraHeight, lessThan(populated.extraHeight));
  });

  test('用合并后的卡图数计算行数，常规卡组随高度和宽度增加而变大', () {
    final deck = _deck(40, 15, 15);
    DeckOverviewLayout fit(double width, double height) =>
        DeckOverviewLayout.fit(Size(width, height), deck, 1);
    final base = fit(580, 580);
    expect(base.fits, isTrue);
    expect(fit(580, 820).mainWidth, greaterThan(base.mainWidth));
    expect(fit(800, 580).mainWidth, greaterThan(base.mainWidth));
    expect(fit(460, 210).fits, isFalse);
    final grouped = _deck(20, 7, 6);
    grouped.main[0] = const DeckCard(code: 1, count: 3);
    expect(
      DeckOverviewLayout.fit(const Size(580, 580), grouped, 1).mainWidth,
      greaterThan(base.mainWidth),
    );
  });
}
