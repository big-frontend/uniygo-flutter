import 'package:biz/card_image_loader.dart';
import 'package:cardlive/cardlive.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:resource_data/env_config.dart';

/// 独立启动共享舞台，避免依赖账号、数据库和决斗网络。
void main() {
  CardImageLoader.I.urlResolver = EnvConfig.production.getCardImageUrl;
  CardImageLoader.I.fallbackUrlResolvers
    ..clear()
    ..add(
      (code) => 'https://cdntx.moecube.com/images/ygopro-images-zh-CN/$code.jpg',
    );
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
