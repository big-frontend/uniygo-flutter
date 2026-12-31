import 'package:biz/route.dart';
import 'package:biz/util/duel_invite.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:uniygopro/invite_api.dart';
import 'package:uniygopro/invite_entry.dart';

void main() {
  testWidgets('冷启动等待开屏、微信和系统回调去重、热启动不打断对局', (tester) async {
    final navigation = GoRouter(
      initialLocation: Routes.splash,
      routes: [
        for (final path in [Routes.splash, Routes.home, Routes.duelRoom])
          GoRoute(
            path: path,
            builder: (_, _) => Scaffold(body: Text(path)),
          ),
      ],
    );
    addTearDown(navigation.dispose);
    const origin = 'https://play.example.org';
    final api = InviteApi(
      origin,
      client: MockClient(
        (request) async => http.Response(
          '{"room":"123456","h":"koishi.momobako.com","p":1408}',
          200,
        ),
      ),
    );
    final joined = <String>[];
    final entry = InviteEntry(api, navigation, (context, local) async {
      joined.add(DuelInvite.tryParse(local)!.roomId);
    });
    navigation.routerDelegate.addListener(entry.schedule);
    entry.receive('$origin/?invite=0123456789ABCDabcdefg1');
    await tester.pumpWidget(MaterialApp.router(routerConfig: navigation));
    await tester.pumpAndSettle();
    expect(joined, isEmpty);
    navigation.go(Routes.home);
    await tester.pumpAndSettle();
    expect(joined, ['123456']);
    entry.receive('$origin/i/0123456789ABCDabcdefg1');
    await tester.pumpAndSettle();
    expect(joined, hasLength(1));
    entry.receive('$origin/i/0123456789ABCDabcdefg2');
    await tester.pumpAndSettle();
    expect(joined, hasLength(2));
    navigation.go(Routes.duelRoom);
    await tester.pumpAndSettle();
    entry.receive('$origin/i/0123456789ABCDabcdefg3');
    await tester.pumpAndSettle();
    expect(joined, hasLength(2));
    expect(find.textContaining('请先退出'), findsOneWidget);
  });
}
