import 'package:biz/card_image_loader.dart';
import 'package:biz/widgets/card_image.dart';
import 'package:cardlive/src/card_live_page.dart';
import 'package:cardlive/src/stage/stage_controller.dart';
import 'package:cardlive/src/monster_catalog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resource_data/env_config.dart';

void main() {
  testWidgets('卡库预览按原卡卡密选择大图', (tester) async {
    CardImageLoader.I.urlResolver = EnvConfig.production.getCardImageUrl;
    addTearDown(() => CardImageLoader.I.urlResolver = null);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1300, 850);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(home: CardLivePage(stageBuilder: (_, _) => const SizedBox())),
    );
    final scroller = find.descendant(
      of: find.byKey(const ValueKey('cardlive-library-scroll')),
      matching: find.byType(Scrollable),
    );
    for (final code in [
      70095154,
      58604027,
      10000000,
      10000020,
      10000010,
      79856792,
    ]) {
      final monster = monsterCatalog.singleWhere((m) => m.code == code);
      final card = find.byKey(ValueKey('cardlive-monster-${monster.id}'));
      await tester.scrollUntilVisible(card, 280, scrollable: scroller);
      await tester.pumpAndSettle();
      await tester.tap(card);
      await tester.pumpAndSettle();
      final preview = tester.widget<CardImage>(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(CardImage),
        ),
      );
      expect(preview.code, code);
      expect(
        CardImageLoader.I.urlsFor(code).first,
        EnvConfig.production.getCardImageUrl(code),
      );
      await tester.tap(find.byTooltip('关闭预览'));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('横竖布局切换时保留已加载的场景和焦点', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 600);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    late StageController stage;
    const key = ValueKey('persistent-scene');
    await tester.pumpWidget(
      MaterialApp(
        home: CardLivePage(
          stageBuilder: (_, controller) {
            stage = controller;
            return const SizedBox.expand(key: key);
          },
        ),
      ),
    );
    final dragon = stage.add(
      monsterCatalog.singleWhere((m) => m.code == 74677422),
    );
    stage.markReady(dragon);
    stage.focus(dragon.id);
    await tester.pump();
    final scene = tester.element(find.byKey(key));
    for (final size in [const Size(1300, 850), const Size(390, 844)]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(tester.element(find.byKey(key)), same(scene));
      expect(stage.focusedId, dragon.id);
      expect(stage.actors.single.status, StageActorStatus.ready);
    }
  });

  for (final size in [
    const Size(1300, 850),
    const Size(390, 844),
    const Size(844, 390),
  ]) {
    testWidgets('舞台在 $size 预览不登台、添加去重、独立退场和清空', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      late StageController stage;
      await tester.pumpWidget(
        MaterialApp(
          home: CardLivePage(
            stageBuilder: (_, controller) {
              stage = controller;
              return const ColoredBox(
                key: ValueKey('scene-test-double'),
                color: Colors.black,
              );
            },
          ),
        ),
      );
      expect(find.text('舞台，等你开场'), findsOneWidget);
      final initialSceneSize = tester.getSize(
        find.byKey(const ValueKey('scene-test-double')),
      );
      final card = find.byKey(const ValueKey('cardlive-monster-cyber-dragon'));
      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(stage.actors, isEmpty);
      expect(find.byType(Dialog), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('cardlive-preview-add')));
      await tester.pumpAndSettle();
      expect(stage.actors, hasLength(1));
      expect(
        tester
            .widget<IconButton>(
              find.byKey(const ValueKey('cardlive-add-cyber-dragon')),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('cardlive-preview-add')),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.byTooltip('关闭预览'));
      await tester.pumpAndSettle();
      expect(stage.actors, hasLength(1));
      stage.add(monsterCatalog[4]);
      await tester.pump();
      expect(stage.actors, hasLength(2));
      expect(
        tester.getSize(find.byKey(const ValueKey('scene-test-double'))),
        initialSceneSize,
      );
      expect(find.text('2 位在场'), findsOneWidget);
      expect(find.text('舞台，等你开场'), findsNothing);
      expect(find.byKey(const ValueKey('scene-test-double')), findsOneWidget);
      final first = stage.actors.first;
      final second = stage.actors.last;
      await tester.tap(find.byKey(ValueKey('cardlive-remove-${first.id}')));
      await tester.pump();
      expect(stage.actors.single.id, second.id);
      await tester.tap(find.byKey(const ValueKey('cardlive-clear')));
      await tester.pump();
      expect(stage.actors, isEmpty);
      expect(find.text('舞台，等你开场'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
