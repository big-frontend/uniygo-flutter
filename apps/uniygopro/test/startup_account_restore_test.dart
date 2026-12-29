import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uniygopro/splash/splash_page.dart';

Future<void> _noopPreload() async {}

void main() {
  for (final skip in [false, true]) {
    testWidgets('已登录启动${skip ? '跳过开屏' : '自动离开开屏'}直接进入主页', (tester) async {
      SharedPreferences.setMockInitialValues({
        'mycard_account': jsonEncode({
          'id': 42,
          'username': 'kaiba',
          'name': '海马',
          'email': '',
          'token': 'saved-session',
          'external_id': 42,
        }),
      });
      final router = GoRouter(
        initialLocation: '/splash',
        routes: [
          GoRoute(
            path: '/splash',
            builder: (_, _) => const SplashPage(preloadDatabase: _noopPreload),
          ),
          GoRoute(
            path: '/home',
            builder: (_, _) => const Text('restored-home'),
          ),
          GoRoute(
            path: '/login',
            builder: (_, _) => const Text('unexpected-login'),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(child: MaterialApp.router(routerConfig: router)),
      );
      if (skip) {
        await tester.tap(find.text('决斗终端'));
      } else {
        await tester.pump(const Duration(seconds: 2));
        await tester.pump(const Duration(milliseconds: 320));
      }
      await tester.pumpAndSettle();
      expect(find.text('restored-home'), findsOneWidget);
      expect(find.text('unexpected-login'), findsNothing);
    });
  }
}
