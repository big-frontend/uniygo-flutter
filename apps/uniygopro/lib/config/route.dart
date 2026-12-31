import 'package:biz/route.dart';
import 'package:account_mycard/mycard_account_provider.dart';
export 'package:biz/route.dart';
import 'package:biz/replay/duel_recording.dart';
import 'package:cardlive/cardlive.dart' show CardLivePage;
import 'package:account/account.dart' show LoginPage;
import 'package:biz/service_providers.dart';
import 'package:biz/settings/system_ui.dart';
import 'package:biz/ygo_sound_service.dart';
import 'package:duel_room1/duel_room_page.dart';
import 'package:duel_room1/replay/replay_page.dart';
import 'package:duel_room2/duel_room2.dart';
import 'package:duel_room3/duel_room_page.dart';
import 'package:debug/duel_3d_preview_page.dart';
import 'package:debug/duel_1_preview_page.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/widgets.dart' show Widget;

import '../home/home_page.dart';
import '../create_room/create_room_page.dart';
import '../splash/splash_page.dart';
import 'package:ygo_settings/ygo_settings.dart';
import 'package:deck_hub1/deck_hub.dart';

/// 启动时恢复偏好（main.dart 初始化期调用）。
Future<void> restore() async {
  final container = duelRoomServiceContainer;
  await Future.wait([
    container.read(ygoSettingsProvider.notifier).ensureLoaded(),
    container.read(myCardAccountProvider.notifier).ensureLoaded(),
  ]);
  final settings = container.read(ygoSettingsProvider);
  await applySystemUi();
  YgoSoundService.enabled = settings.soundEnabled;
}

Widget buildDuelRoom(Map<String, Object?> args, DuelRoomRenderer renderer) =>
    switch (renderer) {
      DuelRoomRenderer.room3d => DuelRoomPage3D(args: args),
      DuelRoomRenderer.riding when DuelRoomRenderer.ridingAvailable =>
        RidingRoomPage(args: args),
      _ => DuelRoomPage(args: args),
    };

final router = GoRouter(
  initialLocation: Routes.splash,
  // 路由切换后重新压一遍沉浸式（Android 弹窗后会还回导航栏）。
  observers: [systemUiRouteObserver],
  routes: [
    GoRoute(path: Routes.splash, builder: (_, _) => const SplashPage()),
    GoRoute(path: Routes.login, builder: (_, _) => const LoginPage()),
    // 根路径统一进入主页（主页自身用 /home，便于直接分享/深链）。
    GoRoute(path: '/', redirect: (_, _) => Routes.home),
    GoRoute(path: Routes.home, builder: (_, _) => const HomePage()),
    GoRoute(
      path: Routes.settings,
      pageBuilder: (context, state) => CustomTransitionPage<void>(
        key: state.pageKey,
        opaque: false,
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        transitionsBuilder: (context, animation, secondaryAnimation, child) =>
            child,
        child: const YgoSettingsPage(),
      ),
    ),
    GoRoute(
      path: Routes.createRoom,
      builder: (_, state) => CreateRoomPage(autoStart: state.extra == 'start'),
    ),
    GoRoute(
      path: Routes.duelRoom,
      redirect: (_, state) =>
          state.extra is Map<String, Object?> ? null : Routes.home,
      builder: (_, state) {
        final args = state.extra! as Map<String, Object?>;
        return buildDuelRoom(
          args,
          duelRoomServiceContainer.read(ygoSettingsProvider).duelRoomRenderer,
        );
      },
    ),
    GoRoute(path: Routes.cardLive, builder: (_, _) => const CardLivePage()),
    GoRoute(
      path: Routes.duelRoomPreview,
      builder: (_, _) => const Duel1PreviewPage(),
    ),
    GoRoute(
      path: Routes.duelRoom2Preview,
      builder: (_, _) => RidingDuelPage(soundEnabled: YgoSoundService.enabled),
    ),
    GoRoute(
      path: Routes.duelRoom3Preview,
      builder: (_, _) => const Duel3DPreviewPage(),
    ),
    GoRoute(
      path: Routes.deckEditor,
      builder: (_, state) => createDeckEditorPage(
        state.extra is Map<String, Object?>
            ? state.extra as Map<String, Object?>
            : null,
      ),
    ),
    GoRoute(
      path: Routes.deckHub,
      builder: (_, state) => createDeckHubPage(
        state.extra is Map<String, Object?>
            ? state.extra as Map<String, Object?>
            : null,
      ),
    ),
    GoRoute(
      path: Routes.cardPool,
      builder: (_, _) => createCardPoolPage(),
    ),
    GoRoute(
      path: Routes.cardPack,
      builder: (_, _) => createCardPackPage(),
    ),
    GoRoute(path: Routes.replays, builder: (_, _) => const ReplayListPage()),
    GoRoute(
      path: Routes.replay,
      builder: (_, state) => state.extra is DuelRecording
          ? ReplayPage(recording: state.extra! as DuelRecording)
          : const ReplayListPage(),
    ),
  ],
);
