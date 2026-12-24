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
    expect(game.handBarsVisible, isTrue);
    expect(game.handFanSelfComponent.barVisible, isTrue);
    expect(game.handFanOppComponent.barVisible, isTrue);
    expect(find.byKey(const ValueKey('duel-log-button')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
