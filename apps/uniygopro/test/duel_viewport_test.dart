import 'package:biz/route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:uniygopro/app.dart';

void main() {
  testWidgets('决斗、三种预览和回放跟随窗口，设置继承底页，离开后恢复原画布', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(844, 390);
    tester.view.padding = const FakeViewPadding(left: 32);
    addTearDown(tester.view.reset);
    final router = GoRouter(
      routes: [
        for (final path in [
          '/',
          Routes.duelRoom,
          Routes.duelRoomPreview,
          Routes.duelRoom2Preview,
          Routes.duelRoom3Preview,
          Routes.replay,
          Routes.settings,
        ])
          GoRoute(
            path: path,
            builder: (_, _) => SizedBox.expand(key: ValueKey(path)),
          ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      AppViewport(
        router: router,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    MediaQueryData media(String route) =>
        MediaQuery.of(tester.element(find.byKey(ValueKey(route))));
    for (final path in [
      Routes.duelRoom,
      Routes.duelRoomPreview,
      Routes.duelRoom2Preview,
      Routes.duelRoom3Preview,
      Routes.replay,
    ]) {
      router.go(path);
      await tester.pumpAndSettle();
      expect(media(path).size, const Size(844, 390));
      expect(media(path).padding.left, 32);
    }
    router.push(Routes.settings);
    await tester.pumpAndSettle();
    expect(media(Routes.settings).size, const Size(844, 390));
    router.pop();
    tester.view.physicalSize = const Size(1640, 900);
    await tester.pumpAndSettle();
    expect(media(Routes.replay).size, const Size(1640, 900));
    for (final path in [Routes.duelRoom2Preview, Routes.duelRoom3Preview]) {
      router.go(path);
      await tester.pumpAndSettle();
      expect(media(path).size, const Size(1640, 900));
    }
    router.push(Routes.settings);
    await tester.pumpAndSettle();
    expect(media(Routes.settings).size, const Size(1640, 900));
    router.go('/');
    await tester.pumpAndSettle();
    expect(media('/').size, kAppDesignSize);
  });
}
