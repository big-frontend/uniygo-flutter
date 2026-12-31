import 'dart:ui' show PointerDeviceKind;
import 'package:deck_hub1/src/card_pool/card_pool_env.dart';
import 'package:deck_hub1/src/deck_hub_page.dart';
import 'package:deck_hub1/src/widgets/deck_navigation.dart';
import 'package:deck_hub1/src/editor/deck_editor_page.dart';
import 'package:deck_hub1/src/editor/editor_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:biz/service_loader.registrations.g.dart'
    show registerAllServices;
import 'package:service_loader/service_loader.dart';
import 'package:resource_data/card_info.dart';
import 'package:resource_data/ygo_data.dart' show IBanlistService;
import 'package:resource_data/deck_info.dart';
import 'package:resource_data/lf_table.dart';
import 'package:deck_hub1/src/editor/editor_rules.dart';
import 'package:deck_hub1/src/editor/editor_rules_dialog.dart';

class _OfflineEditor extends EditorController {
  @override
  Map<int, LfTable> cachedBanlists(CardPoolEnv env) {
    final service = ServiceFactory.create<IBanlistService>();
    if (env == CardPoolEnv.env1103 || env == CardPoolEnv.env1209) {
      return service.getAllLfTable(type: env.config.type);
    }
    final names = env == CardPoolEnv.env408
        ? ['2006.3.1']
        : ['2026.9 TCG', '2026.9', '2026.10', '2026.7 TCG'];
    final tables = [
      if (env != CardPoolEnv.env408)
        ...service.getAllLfTable(type: CardPoolEnv.env1209.config.type).values,
      for (final (i, name) in names.indexed)
        LfTable(
          name: name,
          lfInfos: {
            i + 1: LfInfo(code: i + 1, limit: LfType.limited, name: name),
          },
        ),
    ];
    return {for (final table in tables) table.hash: table};
  }

  @override
  Future<void> search(String keyword) async {
    state = state.copyWith(
      searchResults: const [CardInfo(code: 123, type: 1, name: '测试怪兽')],
    );
  }

  @override
  List<String> validationErrorsFor(DeckEditState deck) {
    List<CardInfo> expand(List<DeckCard> cards) => [
      for (final c in cards)
        for (var i = 0; i < c.count; i++)
          CardInfo(code: c.code, type: 1, name: '${c.code}'),
    ];
    return ServiceFactory.create<IBanlistService>()
            .validateDeck(
              expand(deck.main),
              expand(deck.extra),
              expand(deck.side),
              0,
            )
            ?.errors ??
        const [];
  }
}

void main() {
  setUpAll(registerAllServices);
  testWidgets('编辑器在窄窗口切换面板、平板双栏、桌面三栏，跨断点保留搜索和焦点', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(320, 640));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [editorControllerProvider.overrideWith(_OfflineEditor.new)],
        child: const MaterialApp(home: DeckEditorPage()),
      ),
    );
    await tester.pumpAndSettle();
    final pool = find.byKey(const Key('deck-editor-pool'));
    final deck = find.byKey(const Key('deck-editor-deck'));
    final detail = find.byKey(const Key('deck-editor-detail'));
    final search = find.byKey(const Key('deck-editor-search'));
    expect(pool, findsOneWidget);
    expect(deck, findsNothing);
    await tester.enterText(search, '测试');
    await tester.pump();
    await tester.tap(find.byKey(const Key('inspect-pool-123')));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(detail, findsOneWidget);
    expect(find.text('测试怪兽'), findsOneWidget);
    await tester.tap(find.byKey(const Key('editor-pane-1')));
    await tester.pumpAndSettle();
    expect(deck, findsOneWidget);
    for (final size in [
      const Size(568, 320),
      const Size(640, 360),
      const Size(680, 750),
      const Size(844, 390),
      const Size(1024, 768),
      const Size(1060, 600),
      const Size(1440, 900),
      const Size(2560, 1080),
      const Size(3440, 1440),
    ]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('测试'), findsOneWidget);
      final bar = tester.getRect(find.byKey(const Key('deck-editor-header')));
      expect(bar.left, 0);
      expect(bar.right, size.width);
      if (size.width >= 2560) {
        expect(tester.getRect(detail).right, closeTo(size.width - 14, .01));
        expect(
          tester.getSize(find.byKey(const Key('inspect-pool-123'))).width,
          lessThan(100),
        );
      }
      expect(tester.getTopRight(pool).dx, lessThan(tester.getTopLeft(deck).dx));
      if (size.width < 1060) {
        expect(detail, findsNothing);
      } else {
        expect(
          tester.getTopRight(deck).dx,
          lessThan(tester.getTopLeft(detail).dx),
        );
        expect(find.text('测试怪兽'), findsOneWidget);
      }
    }
  });

  testWidgets('从卡组中心打开编辑器，平板横屏和桌面缩放保留工作区与侧栏返回', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [editorControllerProvider.overrideWith(_OfflineEditor.new)],
        child: MaterialApp(
          home: DeckHubPage(
            marketPage: const Center(child: Text('市场内容')),
            myDecksPage: Builder(
              builder: (context) => TextButton(
                onPressed: () =>
                    DeckNavigation.push(context, const DeckEditorPage()),
                child: const Text('进入编辑器'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('进入编辑器'));
    await tester.pumpAndSettle();
    final search = find.byKey(const Key('deck-editor-search'));
    await tester.enterText(search, '测试');
    for (final size in [
      const Size(1024, 768),
      const Size(1080, 810),
      const Size(1180, 820),
      const Size(1280, 800),
      const Size(844, 390),
      const Size(1280, 640),
      const Size(1920, 1080),
    ]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$size');
      expect(tester.widget<TextField>(search).controller!.text, '测试');
      final bar = tester.getRect(find.byKey(const Key('deck-editor-header')));
      expect(bar.left, size.height < 500 ? 0 : 80);
      expect(bar.right, size.width);
      expect(find.byKey(const Key('deck-editor-deck')), findsOneWidget);
      expect(
        find.byKey(const Key('deck-editor-detail')),
        size.width >= 1180 ? findsOneWidget : findsNothing,
      );
    }
    await tester.tap(find.byKey(const Key('deck-market-tab')));
    await tester.pumpAndSettle();
    expect(find.byType(DeckEditorPage), findsNothing);
    expect(find.text('市场内容').hitTestable(), findsOneWidget);
  });

  testWidgets('横屏加减卡、切换副卡组和撤销重做不丢失搜索与名称', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(844, 390);
    addTearDown(tester.view.reset);
    final controller = _OfflineEditor();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [editorControllerProvider.overrideWith(() => controller)],
        child: const MaterialApp(home: DeckEditorPage()),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tap(String id, {String? zone}) async {
      final key = find.byKey(Key(id));
      final target = zone == null
          ? key
          : find.descendant(
              of: find.byKey(Key('deck-overview-$zone')),
              matching: key,
            );
      expect(target.hitTestable(), findsOneWidget, reason: id);
      await tester.tap(target);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    await tester.enterText(find.byKey(const Key('deck-editor-search')), '怪兽');
    final poolCard = find.byKey(const Key('inspect-pool-123'));
    Future<void> drag(Finder from, Finder to, PointerDeviceKind kind) async {
      final start = tester.getCenter(from);
      final end = tester.getCenter(to);
      final pointer = await tester.startGesture(start, kind: kind);
      await pointer.moveBy(Offset(end.dx > start.dx ? 32 : -32, 0));
      await tester.pump();
      await pointer.moveTo(end);
      await tester.pump();
      await pointer.up();
      await tester.pumpAndSettle();
    }

    await drag(
      poolCard,
      find.byKey(const Key('deck-overview-main')),
      PointerDeviceKind.mouse,
    );
    expect(find.text('1/60'), findsOneWidget);
    await tester.tap(poolCard);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(poolCard);
    await tester.pumpAndSettle();
    expect(find.text('2/60'), findsOneWidget);
    await drag(
      poolCard,
      find.byKey(const Key('deck-overview-side')),
      PointerDeviceKind.touch,
    );
    expect(find.text('1/15'), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('deck-editor-header')),
        matching: find.byType(TextField),
      ),
      '新构筑',
    );
    await tap('deck-editor-undo');
    expect(find.text('副卡组为空'), findsOneWidget);
    await tap('deck-editor-redo');
    await tap('inspect-deck-123', zone: 'side');
    expect(find.text('移出副卡组'), findsOneWidget);
    await tap('deck-editor-detail-action');
    await tap('editor-pane-1');
    expect(find.text('副卡组为空'), findsOneWidget);
    expect(find.text('怪兽'), findsWidgets);
    expect(find.text('新构筑'), findsOneWidget);
    await tap('deck-editor-undo');
    await drag(
      find.descendant(
        of: find.byKey(const Key('deck-overview-side')),
        matching: find.byKey(const Key('inspect-deck-123')),
      ),
      poolCard,
      PointerDeviceKind.mouse,
    );
    expect(find.text('副卡组为空'), findsOneWidget);
    expect(find.text('2/60'), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(find.byKey(const Key('deck-editor-redo')))
          .onPressed,
      isNull,
    );
    await tap('deck-editor-validation');
    expect(find.text('规则与校验'), findsOneWidget);
    final rules = find.byType(EditorRulesDialog);
    Finder environment(String label) =>
        find.descendant(of: rules, matching: find.text(label));
    expect(environment('OCG'), findsOneWidget);
    expect(find.text('2026.10'), findsWidgets);
    await tester.tap(environment('TCG'));
    await tester.pumpAndSettle();
    expect(find.text('2026.9 TCG'), findsWidgets);
    expect(find.text('2026.10'), findsNothing);
    await tester.tap(find.text('408 环境'));
    await tester.pumpAndSettle();
    expect(find.text('2006.3.1'), findsWidgets);
    expect(find.text('2026.9 TCG'), findsNothing);
    await tester.tap(find.text('1103 环境'));
    await tester.pumpAndSettle();
    expect(find.text('2011.3.1'), findsWidgets);
    expect(find.text('2006.3.1'), findsNothing);
    await tester.tap(find.text('1209 环境'));
    await tester.pumpAndSettle();
    expect(find.text('2012.9.1'), findsWidgets);
    expect(find.text('2011.3.1'), findsNothing);
    expect(find.text('主卡组不足 40 张（当前 2 张）'), findsOneWidget);
    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpAndSettle();
    await tap('deck-editor-zone-main');
    await tap('inspect-pool-123');
    expect(find.text('加入主卡组'), findsOneWidget);
    await tap('deck-editor-detail-action');
    expect(find.text('3/60'), findsOneWidget);
  });

  test('等待室选中历史表，切回最新环境不沿用怀旧表', () async {
    final container = ProviderContainer(
      overrides: [editorControllerProvider.overrideWith(_OfflineEditor.new)],
    );
    addTearDown(container.dispose);
    final editor = container.read(editorControllerProvider.notifier);
    for (final env in [CardPoolEnv.env1103, CardPoolEnv.env1209]) {
      final hash = ServiceFactory.create<IBanlistService>()
          .getAllLfTable(type: env.config.type)
          .keys
          .single;
      await editor.loadRoomBanlist(hash);
      expect(container.read(editorControllerProvider).environment, env);
      expect(editor.resolveBanlist()?.hash, hash);
    }
    await editor.loadBanlists(CardPoolEnv.ocg);
    expect(editor.resolveBanlist()?.name, '2026.10');
    await editor.loadBanlists(CardPoolEnv.tcg);
    final older = container
        .read(editorControllerProvider)
        .availableBanlists
        .last;
    await editor.loadBanlists(CardPoolEnv.ocg);
    await editor.loadRoomBanlist(older.hash);
    expect(
      container.read(editorControllerProvider).environment,
      CardPoolEnv.tcg,
    );
    expect(editor.resolveBanlist()?.name, '2026.7 TCG');
  });

  test('失败的加卡不写入历史，切换卡组清空历史', () {
    final container = ProviderContainer(
      overrides: [editorControllerProvider.overrideWith(_OfflineEditor.new)],
    );
    addTearDown(container.dispose);
    final editor = container.read(editorControllerProvider.notifier);
    const info = CardInfo(code: 123, type: 1, name: '怪兽');
    editor.newDeck();
    expect(editor.addCardTo(info, DeckZone.extra), AddCardResult.wrongZone);
    expect(editor.undo(), isNull);
    expect(container.read(editorControllerProvider).dirty, isFalse);
    for (int i = 0; i < 3; i++) {
      editor.addCard(info);
    }
    expect(editor.addCard(info), AddCardResult.copyLimitExceeded);
    expect(editor.undo(), DeckZone.main);
    expect(container.read(editorControllerProvider).deck.countOf(123), 2);
    editor.newDeck();
    expect(editor.undo(), isNull);
    expect(editor.redo(), isNull);
  });
}
