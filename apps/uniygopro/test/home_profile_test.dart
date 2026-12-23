import 'dart:convert';

import 'package:account_mycard/mycard_account_provider.dart';
import 'package:biz/ygo_sound_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uniygopro/home/home_page.dart';

void main() {
  setUp(() {
    YgoSoundService.enabled = false;
  });

  Future<ProviderContainer> pumpHome(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: HomePage()),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('未登录点击左侧玩家块弹出登录弹窗引导登录', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await pumpHome(tester);

    expect(find.text('游客'), findsOneWidget);
    expect(find.text('未登录 · 点击登录'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('home-player-block')));
    await tester.pumpAndSettle();

    expect(find.text('登录 MyCard 账号'), findsOneWidget);
    expect(find.textContaining('登录 MyCard 账号后查看个人信息'), findsOneWidget);
    expect(find.byKey(const ValueKey('mycard-login-username')), findsOneWidget);
    expect(find.byKey(const ValueKey('mycard-login-password')), findsOneWidget);
    expect(find.byKey(const ValueKey('mycard-login-submit')), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('登录 MyCard 账号'), findsNothing);
    expect(find.text('游客'), findsOneWidget);
  });

  testWidgets('已登录点击左侧玩家块弹出个人信息，并可退出登录', (tester) async {
    const account = MyCardAccount(
      id: 42,
      username: 'kaiba',
      name: '海马濑人',
      email: 'kaiba@example.com',
      token: 'tok',
      externalId: 42,
    );
    SharedPreferences.setMockInitialValues({
      'mycard_account': jsonEncode(account.toJson()),
    });
    final container = await pumpHome(tester);
    expect(container.read(myCardAccountProvider), isNotNull);
    expect(find.text('海马濑人'), findsOneWidget);
    expect(find.text('已登录 · 点击查看资料'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('home-player-block')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('home-profile-dialog')), findsOneWidget);
    expect(find.text('个人信息'), findsOneWidget);
    expect(find.text('海马濑人'), findsWidgets);
    expect(find.text('@kaiba'), findsOneWidget);
    expect(find.text('#42'), findsOneWidget);
    expect(find.text('kaiba@example.com'), findsOneWidget);
    expect(find.text('MyCard'), findsOneWidget);
    expect(find.byKey(const ValueKey('profile-logout')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('profile-logout')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('home-profile-dialog')), findsNothing);
    expect(container.read(myCardAccountProvider), isNull);
    expect(find.text('游客'), findsOneWidget);
    expect(find.text('未登录 · 点击登录'), findsNothing);

    // 退出后再次点击：进入登录弹窗。
    await tester.tap(find.byKey(const ValueKey('home-player-block')));
    await tester.pumpAndSettle();
    expect(find.text('登录 MyCard 账号'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
  });
}
