import 'package:cardlive/cardlive.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// 独立启动共享舞台，避免依赖账号、数据库和决斗网络。
void main() {
  runApp(
    MaterialApp.router(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true),
      routerConfig: GoRouter(
        initialLocation: '/card-live',
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) =>
                const Scaffold(body: Center(child: Text('CardLive Preview'))),
          ),
          GoRoute(path: '/card-live', builder: (_, _) => const CardLivePage()),
        ],
      ),
    ),
  );
}
