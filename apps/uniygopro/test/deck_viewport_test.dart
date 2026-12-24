import 'package:biz/route.dart';
import 'package:deck_hub1/deck_hub.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:uniygopro/app.dart';

void main() {
  testWidgets('卡组路由从缺口边缘铺到窗口右侧，退出恢复原画布', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(844, 390);
    tester.view.padding = const FakeViewPadding(
      left: 47,
      right: 32,
      bottom: 21,
    );
    addTearDown(tester.view.reset);

    const marker = Key('marker');
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const SizedBox.expand(key: marker),
        ),
        GoRoute(
          path: Routes.deckHub,
          builder: (_, _) => const DeckHubPage(
            myDecksPage: Text('mine'),
            marketPage: Text('market'),
          ),
        ),
        GoRoute(
          path: Routes.deckEditor,
          builder: (_, _) => const SizedBox.expand(key: marker),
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
    Size mediaSize() => MediaQuery.sizeOf(tester.element(find.byKey(marker)));
    expect(mediaSize(), kAppDesignSize);
    router.push(Routes.deckHub);
    await tester.pumpAndSettle();
    final header = find.byKey(const Key('deck-hub-header'));
    expect(tester.getSize(header).width, 844);
    expect(tester.getTopLeft(header).dx, 0);
    await tester.tap(find.byKey(const Key('deck-market-tab')));
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(2560, 1080);
    await tester.pumpAndSettle();
    final rail = tester.getRect(find.byKey(const Key('deck-hub-rail')));
    expect(rail.left, 0);
    expect(rail.height, 1080);
    expect(tester.getRect(header).left, rail.right);
    expect(tester.getRect(header).right, 2560);
    expect(find.text('market'), findsOneWidget);
    await tester.tap(find.byKey(const Key('deck-hub-back')));
    await tester.pumpAndSettle();
    expect(mediaSize(), kAppDesignSize);
    router.push(Routes.deckEditor);
    await tester.pumpAndSettle();
    expect(mediaSize(), const Size(2560, 1080));
    expect(tester.getSize(find.byKey(marker)), mediaSize());
    router.pop();
    await tester.pumpAndSettle();
    expect(mediaSize(), kAppDesignSize);
  });
}
