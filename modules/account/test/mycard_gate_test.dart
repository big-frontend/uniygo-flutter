/// MyCard 登录门控（requireMyCardAccount）的 widget 测试。
///
/// 这部分覆盖原先挂在旧建房/加入房间表单上的用例：门控逻辑在
/// account 模块中的 mycard_gate.dart，与表单无关。
library;

import 'dart:convert';

import 'package:account_mycard/mycard_account_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:account/account.dart';

import '../lib/login/mycard_gate.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  /// 一个按钮：点击后走门控，结果回调给测试。
  Widget host(void Function(MyCardAccount?) onDone) {
    return ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) {
              ref.watch(myCardAccountProvider);
              return Builder(
                builder: (ctx) => Center(
                  child: TextButton(
                    onPressed: () async =>
                        onDone(await requireMyCardAccount(ctx, reason: '测试原因')),
                    child: const Text('开始'),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  testWidgets('未登录：弹出登录框，取消后中止（返回 null）', (tester) async {
    MyCardAccount? result;
    var done = false;

    await tester.pumpWidget(
      host((v) {
        done = true;
        result = v;
      }),
    );
    await tester.tap(find.text('开始'));
    await tester.pumpAndSettle();

    expect(done, isFalse, reason: '门控应等待用户操作');
    expect(find.text('登录 MyCard 账号'), findsOneWidget);
    expect(find.text('测试原因'), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    expect(done, isTrue);
    expect(result, isNull);
    expect(find.text('登录 MyCard 账号'), findsNothing);
  });

  testWidgets('未登录：用户名/密码为空时本地报错，不发请求', (tester) async {
    await tester.pumpWidget(host((_) {}));
    await tester.tap(find.text('开始'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('mycard-login-submit')));
    await tester.pump();

    expect(find.text('请输入用户名和密码'), findsOneWidget);
    expect(find.text('登录 MyCard 账号'), findsOneWidget);
  });

  testWidgets('已登录：不弹登录框，直接返回当前账号', (tester) async {
    const account = MyCardAccount(
      id: 42,
      username: 'kai',
      name: '',
      email: '',
      token: 'tok',
      externalId: 12345,
    );
    SharedPreferences.setMockInitialValues({
      'mycard_account': jsonEncode(account.toJson()),
    });
    MyCardAccount? result;

    await tester.pumpWidget(host((v) => result = v));
    await tester.pumpAndSettle();
    await tester.tap(find.text('开始'));
    await tester.pumpAndSettle();

    expect(find.text('登录 MyCard 账号'), findsNothing);
    expect(result?.username, 'kai');
  });
}
