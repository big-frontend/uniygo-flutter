import 'package:biz/widgets/duel_tools/duel_room_tools.dart';
import 'package:biz/service_loader.registrations.g.dart';
import 'package:debug/duel_1_preview_page.dart';
import 'package:duel_room1/field/duel_field_game.dart';
import 'package:flame_riverpod/flame_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('2D 场景预览显示全部常驻布局（手牌栏 + 工具条）', (tester) async {
    SharedPreferences.setMockInitialValues({});
    registerAllServices();
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: Duel1PreviewPage()));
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
    expect(find.byKey(const ValueKey('duel-log-button')), findsOneWidget);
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
        closeTo(spec.scale, 1e-6),
      );
      expect(
        game.camera.viewfinder.zoom * game.boardContentHeight,
        closeTo(spec.stageRect.height, 1),
      );
      expect(tester.takeException(), isNull);
    }
  });
}
