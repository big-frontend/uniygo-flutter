import 'package:biz/route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ygo_settings/ygo_settings.dart';
import 'package:uniygopro/app.dart';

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
    await tester.pumpAndSettle();
  }

  testWidgets('从设置页点击 2D/3D 场景预览应进入预览页并可返回', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('HOME')),
        ),
        GoRoute(
          path: Routes.settings,
          pageBuilder: (context, state) => CustomTransitionPage<void>(
            key: state.pageKey,
            opaque: false,
            transitionDuration: Duration.zero,
            reverseTransitionDuration: Duration.zero,
            transitionsBuilder:
                (context, animation, secondaryAnimation, child) => child,
            child: const YgoSettingsPage(),
          ),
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
    expect(router.routerDelegate.currentConfiguration.last.matchedLocation,
        Routes.duelRoomPreview);

    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('HOME'), findsOneWidget);

    await openSettingsAndTap(tester, router, '3D 场景预览');
    expect(find.text('PREVIEW_3D'), findsOneWidget);
    expect(find.text('设置'), findsNothing);
    expect(router.routerDelegate.currentConfiguration.last.matchedLocation,
        Routes.duelRoom3Preview);

    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('HOME'), findsOneWidget);
  });
}
