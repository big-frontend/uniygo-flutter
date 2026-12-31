import 'package:deck_hub1/src/card_pool/card_pool_env.dart';
import 'package:deck_hub1/src/widgets/card_filter_dialog.dart';
import 'package:deck_hub1/src/widgets/card_search_filter.dart';
import 'package:deck_hub1/src/editor/deck_editor_page.dart';
import 'package:deck_hub1/src/editor/editor_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Editor extends EditorController {
  final _submissions = <CardSearchFilter>[];

  @override
  Future<void> loadBanlists([CardPoolEnv? environment]) async {}

  @override
  Future<void> search(String keyword) async {
    state = state.copyWith(query: keyword);
  }

  @override
  Future<void> applyFilter(CardSearchFilter filter) async {
    _submissions.add(filter);
    state = state.copyWith(filter: filter);
  }
}

void main() {
  final open = find.byKey(const Key('deck-editor-advanced-filter'));
  final apply = find.byKey(const Key('card-filter-apply'));
  final light = find.byKey(const Key('filter-怪兽属性-光'));
  final dragon = find.byKey(const Key('filter-怪兽种族-龙'));
  final quick = find.byKey(const Key('filter-魔法种类-速攻'));

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  Future<_Editor> start(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = _Editor();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [editorControllerProvider.overrideWith(() => controller)],
        child: const MaterialApp(home: DeckEditorPage()),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, open);
    expect(find.byType(CardFilterDialog), findsOneWidget);
    return controller;
  }

  testWidgets('怪兽召唤方式合并主卡组和额外卡组怪兽', (tester) async {
    final editor = await start(tester, const Size(844, 390));
    expect(find.text('额外种类'), findsNothing);
    expect(find.text('额外'), findsNothing);
    for (final label in ['通常怪兽', '融合怪兽', '连接怪兽']) {
      await tap(tester, find.byKey(Key('filter-怪兽召唤方式-$label')));
    }
    expect(find.text('全部怪兽'), findsNothing);
    await tap(tester, apply);
    expect(editor._submissions.single.monsterTypes, {0x10, 0x40, 0x4000000});
  });

  testWidgets('横屏同时展示五组条件，选择实时更新，应用只提交一次', (tester) async {
    final editor = await start(tester, const Size(844, 390));
    final scroll = tester.state<ScrollableState>(
      find.descendant(
        of: find.byKey(const Key('card-filter-scroll')),
        matching: find.byType(Scrollable),
      ),
    );
    expect(scroll.position.maxScrollExtent, 0);
    expect(
      tester.getTopLeft(quick).dx,
      greaterThan(tester.getTopRight(dragon).dx),
    );
    await tap(tester, light);
    await tap(tester, dragon);
    await tap(tester, quick);
    expect(find.text('应用筛选  (3)'), findsOneWidget);
    expect(find.text('光属性  ·  龙  ·  速攻魔法'), findsOneWidget);
    expect(editor._submissions, isEmpty);
    await tap(tester, apply);
    final filter = editor._submissions.single;
    expect(filter.monster && filter.spell, isTrue);
    expect(filter.attributes, {0x10});
    expect(filter.races, {0x2000});
    expect(filter.spellTypes, {0x10000});
    expect(find.byType(CardFilterDialog), findsNothing);
    await tap(tester, open);
    expect(find.text('应用筛选  (3)'), findsOneWidget);
    await tap(tester, find.byKey(const Key('card-filter-monster')));
    expect(find.text('速攻魔法'), findsOneWidget);
    await tap(tester, apply);
    expect(editor._submissions.last.monster, isFalse);
    expect(editor._submissions.last.conditionCount, 1);
  });

  testWidgets('横屏编辑器和筛选铺至缺口区域，放大字体仍可应用', (tester) async {
    tester.view.padding = const FakeViewPadding(
      left: 47,
      right: 47,
      bottom: 21,
    );
    await start(tester, const Size(844, 390));
    final area = tester.getRect(find.byKey(const Key('card-filter-scroll')));
    final header = tester.getRect(
      find.byKey(const Key('deck-editor-header'), skipOffstage: false),
    );
    expect(header.left, 0);
    expect(header.right, 844);
    expect(area.left, lessThan(47));
    expect(area.right, greaterThan(844 - 47));
    expect(apply.hitTestable(), findsOneWidget);
    await tap(tester, dragon);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(apply.hitTestable(), findsOneWidget);
    await tap(tester, apply);
  });

  testWidgets('640 横屏无需滚动即可选到最后一排', (tester) async {
    await start(tester, const Size(640, 360));
    final body = tester.getRect(find.byKey(const Key('card-filter-scroll')));
    for (final label in ['怪兽种族-幻兽神', '陷阱种类-陷阱怪兽']) {
      final option = find.byKey(Key('filter-$label'));
      expect(tester.getBottomRight(option).dy, lessThanOrEqualTo(body.bottom));
      await tap(tester, option);
    }
    expect(find.text('应用筛选  (2)'), findsOneWidget);
  });

  testWidgets('关闭放弃草稿，重置需应用才生效，保留搜索词', (tester) async {
    final editor = await start(tester, const Size(1280, 720));
    await tap(tester, light);
    await tap(tester, find.byTooltip('关闭'));
    expect(editor._submissions, isEmpty);
    final search = find.byKey(const Key('deck-editor-search'));
    await tester.enterText(search, '青眼');
    await tap(tester, open);
    expect(find.text('全部怪兽'), findsOneWidget);
    await tap(tester, quick);
    await tap(tester, apply);
    await tap(tester, open);
    await tap(tester, find.text('重置'));
    expect(editor._submissions, hasLength(1));
    expect(find.text('全部怪兽'), findsOneWidget);
    await tap(tester, apply);
    expect(editor._submissions.last.isDefault, isTrue);
    expect(find.text('青眼'), findsOneWidget);
  });

  testWidgets('小横屏保持双栏，内容可滚动，改变窗口保留草稿', (tester) async {
    final editor = await start(tester, const Size(568, 320));
    expect(find.byKey(const Key('deck-editor-deck')), findsOneWidget);
    await tap(tester, light);
    final last = find.byKey(const Key('filter-陷阱种类-陷阱怪兽'));
    final original = tester.getRect(apply);
    await tester.ensureVisible(last);
    await tester.pumpAndSettle();
    expect(tester.getRect(apply), original);
    await tap(tester, last);
    for (final size in [
      const Size(640, 360),
      const Size(720, 360),
      const Size(1024, 768),
      const Size(1440, 900),
      const Size(420, 600),
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$size');
      expect(find.text('应用筛选  (2)'), findsOneWidget);
      expect(apply.hitTestable(), findsOneWidget);
    }
    await tap(tester, apply);
    expect(editor._submissions.single.trapTypes, {0x100});
  });
}
