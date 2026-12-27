import 'package:biz/duel/field/select_provider.dart';
import 'package:biz/duel/states/select/select_prompt.dart';
import 'package:duel_room1/widgets/duel_tools/duel_room_tools.dart';
import 'package:biz/service_loader.registrations.g.dart';
import 'package:debug/duel_1_preview_page.dart';
import 'package:duel_room1/field/duel_field_game.dart';
import 'package:duel_room1/field/duel_field_page.dart' show fieldHudAnchorForLayout;
import 'package:duel_room1/field/duel_select_prompt.dart';
import 'package:flame_riverpod/flame_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:service_loader/service_loader.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('2D 场景预览显示全部常驻布局（手牌栏 + 工具条）', (tester) async {
    SharedPreferences.setMockInitialValues({});
    registerAllServices();
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: Duel1PreviewPage())),
    );
    // Flame onLoad / 组件装配是异步的，不能用 pumpAndSettle（游戏持续出帧）。
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    final state = tester.state(
      find.byWidgetPredicate((w) => w is RiverpodAwareGameWidget),
    );
    final game = (state as dynamic).game as DuelFieldGame;
    expect(game.isSceneReady, isTrue);
    expect(game.boardState.selfHand.length, 20);
    expect(game.handBarsVisible, isTrue);
    expect(game.handFanSelfComponent.barVisible, isTrue);
    expect(game.handFanOppComponent.barVisible, isTrue);
    expect(find.byTooltip('决斗日志'), findsOneWidget);
    for (final size in [
      const Size(844, 390),
      const Size(1180, 820),
      const Size(3840, 2160),
    ]) {
      tester.view.physicalSize = size;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final spec = game.activeLayout;
      expect(spec.viewport.width, size.width);
      final slot = game.fieldCardsComponent.slots.firstWhere(
        (slot) =>
            slot.position.x > 0 &&
            slot.position.y == 0 &&
            slot.position.x < 200,
      );
      expect(game.fieldCardsComponent.hitTest(slot.position), same(slot));
      expect(slot.position.x, closeTo(84 * spec.columnStretch, .01));
      expect(
        game.phaseRailComponent.position.x,
        greaterThan(slot.position.x * 3 + 34),
      );
      if (size.width == 844) expect(spec.columnStretch, greaterThan(1.2));
      expect(
        tester.widget<DuelRoomTools>(find.byType(DuelRoomTools)).scale,
        closeTo(spec.toolbarScale, 1e-6),
      );
      // 三组工具：设置右上角；沟通组（日志+聊天）贴轨道右侧水平并排；
      // 连锁/托管组贴棋盘右缘（被轨道左缘挡住时取较大者）垂直排列。
      final anchor = fieldHudAnchorForLayout(spec);
      final tools = tester.widget<DuelRoomTools>(find.byType(DuelRoomTools));
      expect(tools.railRect, anchor.railRect);
      expect(tools.boardRight, closeTo(anchor.boardRight, 1e-6));
      // 3840×2160 下工具层 DPR 换算与屏幕坐标不同，仅断言前两档。
      if (size.width > 960 && size.width < 3000) {
        final s2 = spec.toolbarScale;
        final settingsCenter = tester.getCenter(find.byTooltip('设置'));
        expect(settingsCenter.dx, greaterThan(spec.viewport.width * .8));
        expect(settingsCenter.dy, lessThan(spec.viewport.height * .2));
        final logRect = tester.getRect(find.byTooltip('决斗日志'));
        final chatRect = tester.getRect(find.byTooltip('聊天'));
        // 沟通组在轨道右侧水平并排（y 相同、x 递增），并贴轨道右缘。
        expect(chatRect.top, closeTo(logRect.top, 1.0));
        expect(chatRect.left, greaterThan(logRect.right - .01));
        expect(
          logRect.left,
          closeTo((anchor.railRect.right / s2 + 6) * s2, 2.0),
        );
        final chainRect = tester.getRect(find.byTooltip('连锁响应'));
        final chainAnchor = anchor.boardRight / s2 > anchor.railRect.left / s2
            ? anchor.boardRight / s2
            : anchor.railRect.left / s2;
        expect(chainRect.left, closeTo((chainAnchor - 6 - 48) * s2, 2.0));
        expect(chainRect.width, closeTo(48 * s2, 1.0));
      }
      expect(
        game.camera.viewfinder.zoom * game.boardContentHeight,
        closeTo(spec.stageRect.height, 1),
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('选择提示 / 确认弹层 / 随机判定调试项可用', (tester) async {
    SharedPreferences.setMockInitialValues({});
    ServiceFactory.clear();
    registerAllServices();
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: Duel1PreviewPage())),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    final ctx = tester.element(find.byType(DuelSelectPrompt));
    final container = ProviderScope.containerOf(ctx, listen: false);

    Future<void> tapLabel(String label) async {
      final f = find.text(label);
      await tester.ensureVisible(f);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(f);
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    // 是否 / 效果确认 → 模态屏障 + 确认/是/否按钮。
    await tapLabel('是否 / 效果确认');
    expect(container.read(selectProvider).currentSelect, isA<EffectYnPrompt>());
    final barrier = find.byKey(const ValueKey('select-modal-barrier'));
    expect(barrier, findsOneWidget);
    expect(find.descendant(of: barrier, matching: find.text('是')), findsOneWidget);
    expect(find.descendant(of: barrier, matching: find.text('否')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 取消当前选择 → 屏障消失。
    await tapLabel('取消当前选择');
    expect(container.read(selectProvider).currentSelect, isNull);
    expect(find.byKey(const ValueKey('select-modal-barrier')), findsNothing);

    // 多卡确认面板 → 出现标题与卡片，可关闭。
    await tapLabel('确认（多卡面板）');
    expect(find.text('演示：确认卡片'), findsOneWidget);
    await tapLabel('关闭确认弹层');
    expect(find.text('演示：确认卡片'), findsNothing);
    expect(tester.takeException(), isNull);

    // 卡网格选择弹窗。
    await tapLabel('卡网格');
    expect(container.read(selectProvider).currentSelect, isA<CardPrompt>());
    await tapLabel('取消当前选择');
    expect(container.read(selectProvider).currentSelect, isNull);

    // 猜拳出题 → 随机判定浮层出现。
    await tapLabel('猜拳出题');
    expect(find.textContaining('猜拳'), findsWidgets);
    await tapLabel('清空随机判定');
    expect(tester.takeException(), isNull);
  });
}
