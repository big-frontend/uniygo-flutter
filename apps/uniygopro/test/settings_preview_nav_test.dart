import 'package:biz/route.dart';
import 'package:biz/settings/duel_room_renderer.dart';
import 'package:duel_room2/duel_room2.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uniygopro/app.dart';
import 'package:uniygopro/config/route.dart' as host;

void main() {
  Future<void> openSettingsAndTap(
    WidgetTester tester,
    GoRouter router,
    String label,
  ) async {
    router.push(Routes.settings);
    await tester.pumpAndSettle();
    await tester.tap(find.text('对局'));
    await tester.pumpAndSettle();
    final entry = find.text(label);
    await tester.ensureVisible(entry);
    await tester.pumpAndSettle();
    await tester.tap(entry);
    // 骑行中的画面会持续刷新，只等待路由转场。
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
  }

  testWidgets('设置可进入 2D、R2 骑行和 3D 预览，退出后回原页并保留渲染偏好', (tester) async {
    SharedPreferences.setMockInitialValues({'duel_room_renderer': 'room3d'});
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('HOME')),
        ),
        ...host.router.configuration.routes.whereType<GoRoute>().where(
          (route) =>
              route.path == Routes.settings ||
              route.path == Routes.duelRoom2Preview,
        ),
        GoRoute(
          path: Routes.duelRoomPreview,
          builder: (_, _) => const Scaffold(body: Text('PREVIEW_2D')),
        ),
        GoRoute(
          path: Routes.duelRoom3Preview,
          builder: (_, _) => const Scaffold(body: Text('PREVIEW_3D')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        child: AppViewport(
          router: router,
          child: MaterialApp.router(routerConfig: router),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await openSettingsAndTap(tester, router, '2D 场景预览');
    expect(find.text('PREVIEW_2D'), findsOneWidget);
    expect(find.text('设置'), findsNothing);
    expect(
      router.routerDelegate.currentConfiguration.last.matchedLocation,
      Routes.duelRoomPreview,
    );

    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('HOME'), findsOneWidget);

    await openSettingsAndTap(tester, router, 'R2 骑行决斗预览');
    expect(find.byType(RidingDuelPage), findsOneWidget);
    expect(find.text('设置'), findsNothing);
    expect(
      router.routerDelegate.currentConfiguration.last.matchedLocation,
      Routes.duelRoom2Preview,
    );
    await tester.tap(find.text('菜单'));
    await tester.pump();
    await tester.tap(find.text('退出预览'));
    await tester.pumpAndSettle();
    expect(find.text('HOME'), findsOneWidget);
    expect(
      (await SharedPreferences.getInstance()).getString('duel_room_renderer'),
      'room3d',
    );

    await openSettingsAndTap(tester, router, '3D 场景预览');
    expect(find.text('PREVIEW_3D'), findsOneWidget);
    expect(find.text('设置'), findsNothing);
    expect(
      router.routerDelegate.currentConfiguration.last.matchedLocation,
      Routes.duelRoom3Preview,
    );

    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('HOME'), findsOneWidget);
  });

  testWidgets('桌面设置保存骑行偏好，普通房间使用 R2 的联机入口', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(path: '/', builder: (_, _) => const Scaffold()),
        ...host.router.configuration.routes.whereType<GoRoute>().where(
          (route) => route.path == Routes.settings,
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(child: MaterialApp.router(routerConfig: router)),
    );
    await tester.pumpAndSettle();
    await openSettingsAndTap(tester, router, '骑行');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('duel_room_renderer'), 'riding');
    final args = <String, Object?>{'uri': Uri.parse('tcp://127.0.0.1:1')};
    final room = host.buildDuelRoom(args, DuelRoomRenderer.riding);
    expect(room, isA<RidingRoomPage>());
    expect((room as RidingRoomPage).args, same(args));
  }, variant: TargetPlatformVariant.desktop());
}
