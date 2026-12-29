import 'create_room/models/mode_models.dart';
import 'dart:async';

import 'package:biz/card_image_loader.dart';
import 'package:biz/crash_log.dart';
import 'package:biz/service_loader.registrations.g.dart';
import 'package:biz/service_providers.dart';
import 'package:biz/service_singleton.dart';
import 'package:biz/settings/system_ui.dart';
import 'package:biz/util/orientation_lock.dart';
import 'package:duel_room1/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_portal/flutter_portal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uniygopro/config/route.dart';

/// 使用固定画布的页面沿用原设计分辨率。卡组和决斗页面直接使用窗口约束。
const Size kAppDesignSize = Size(1280, 800);

class App extends StatefulWidget {
  const App({super.key});

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  Object? _bootError;
  bool _ready = false;
  bool _servicesRegistered = false;

  @override
  void initState() {
    super.initState();
    unawaited(_bootstrap());
  }

  /// 启动期异步初始化（原 main.dart 内容）。
  ///
  /// 在首帧前完成服务注册/账号恢复等，界面期间显示深色启动占位，
  /// 避免在依赖（SharedPreferences / ServiceSingleton）就绪前构建路由。
  Future<void> _bootstrap() async {
    try {
      if (!_servicesRegistered) {
        // [临时诊断] 全局崩溃捕获落盘（logs/flutter_crash.log），
        // 定位进决斗房间时导航器断言吞掉的原始异常，修复后移除。
        installCrashLogHook();

        // 全应用横屏（仅 Android/iOS 生效；决斗房间同样横屏，无需单独锁）。
        lockAppLandscape();

        registerAllServices();
        _servicesRegistered = true;
      }

      // 从 provider 恢复全部全局设置，并应用全屏/音效等启动副作用。
      await restore();
      await ModeSelection.instance.restore();

      // 注入统一图片加载器的 URL 解析器
      CardImageLoader.I.urlResolver = (int code) =>
          ServiceSingleton.instance.dataService.getCardImageUrl(code);
      // 主源（233 CDN）失败时回退到旧的 moecube 图源。
      CardImageLoader.I.fallbackUrlResolvers
        ..clear()
        ..add(
          (int code) =>
              'https://cdntx.moecube.com/images/ygopro-images-zh-CN/$code.jpg',
        );

      if (!mounted) {
        return;
      }
      setState(() {
        _ready = true;
      });
    } catch (error, stack) {
      debugPrint('App bootstrap failed: $error\n$stack');
      if (mounted) {
        setState(() => _bootError = error);
      }
    }
  }

  void _retry() {
    setState(() => _bootError = null);
    unawaited(_bootstrap());
  }

  @override
  Widget build(BuildContext context) {
    if (_bootError != null) {
      return _BootErrorScreen(error: _bootError!, onRetry: _retry);
    }
    if (!_ready) {
      return const _BootScreen();
    }
    return UncontrolledProviderScope(
      container: duelRoomServiceContainer,
      child: _SystemUiKeeper(
        child: AppViewport(
          router: router,
          child: Portal(
            child: MaterialApp.router(
              title: 'uniygopro',
              localizationsDelegates: [
                AppLocalizations.delegate, // Add this line
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              supportedLocales: [
                Locale('en'), // English
                Locale('es'), // Spanish
              ],
              debugShowCheckedModeBanner: false,
              theme: ThemeData(
                colorScheme: ColorScheme.fromSeed(seedColor: Colors.blueGrey),
                useMaterial3: true,
              ),
              darkTheme: ThemeData(
                brightness: Brightness.dark,
                colorScheme: ColorScheme.dark(
                  primary: const Color(0xFF546E7A),
                  secondary: const Color(0xFFFFB300),
                  surface: const Color(0xFF2A3A4A),
                  onSurface: Colors.white,
                ),
                scaffoldBackgroundColor: const Color(0xFF1E2A38),
                cardColor: const Color(0xFF2A3A4A),
                dividerColor: const Color(0xFF455A64),
                useMaterial3: true,
              ),
              themeMode: ThemeMode.dark,
              routerConfig: router,
            ),
          ),
        ),
      ),
    );
  }
}

/// 启动占位：深色底 + 细进度圈，避免 init 期间白屏。
class _BootScreen extends StatelessWidget {
  const _BootScreen();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: Color(0xFF05070F),
      child: Center(
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: Color(0xFF37E2FF),
          ),
        ),
      ),
    );
  }
}

/// 初始化失败：给出错误信息并可重试（例如本地存储异常）。
class _BootErrorScreen extends StatelessWidget {
  const _BootErrorScreen({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF05070F),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                '启动失败',
                style: TextStyle(
                  color: Color(0xFFEAF2FF),
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '$error',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFF8A93A8), fontSize: 12),
              ),
              const SizedBox(height: 20),
              FilledButton(onPressed: onRetry, child: const Text('重试')),
            ],
          ),
        ),
      ),
    );
  }
}

/// 回到前台时重新进入沉浸式（系统会在输入法/切后台后把系统栏还回来）。
class _SystemUiKeeper extends StatefulWidget {
  const _SystemUiKeeper({required this.child});

  final Widget child;

  @override
  State<_SystemUiKeeper> createState() => _SystemUiKeeperState();
}

class _SystemUiKeeperState extends State<_SystemUiKeeper>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(reapplySystemUi());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(reapplySystemUi());
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Portal、Navigator 和弹窗共用同一坐标系。切换模式时保留应用树及路由状态。
class AppViewport extends StatefulWidget {
  const AppViewport({super.key, required this.router, required this.child});
  final GoRouter router;
  final Widget child;

  @override
  State<AppViewport> createState() => _AppViewportState();
}

class _AppViewportState extends State<AppViewport> {
  late bool _useWindow;

  bool get _usesWindowLayout {
    final matches = widget.router.routerDelegate.currentConfiguration;
    // 设置是透明浮层，应沿用下方页面的坐标系。
    for (final match in matches.matches.reversed) {
      final path = match.matchedLocation;
      if (path == Routes.settings) continue;
      return path == Routes.deckHub ||
          path == Routes.deckEditor ||
          path == Routes.duelRoomPreview ||
          path == Routes.duelRoom2Preview ||
          path == Routes.duelRoom3Preview ||
          path == Routes.replay ||
          path == Routes.duelRoom;
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    _useWindow = _usesWindowLayout;
    widget.router.routerDelegate.addListener(_routeChanged);
  }

  @override
  void didUpdateWidget(AppViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.router != widget.router) {
      oldWidget.router.routerDelegate.removeListener(_routeChanged);
      _useWindow = _usesWindowLayout;
      widget.router.routerDelegate.addListener(_routeChanged);
    }
  }

  // 初次解析深链可能发生在 Router 构建中，等本轮同步通知结束后再更新父级。
  void _routeChanged() {
    scheduleMicrotask(() {
      if (!mounted) return;
      final next = _usesWindowLayout;
      if (next != _useWindow) setState(() => _useWindow = next);
    });
  }

  @override
  void dispose() {
    widget.router.routerDelegate.removeListener(_routeChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final real = MediaQuery.of(context);
    final size = _useWindow ? real.size : kAppDesignSize;
    final keyboard = real.size.height <= 0
        ? 0.0
        : real.viewInsets.bottom * size.height / real.size.height;
    return FittedBox(
      fit: _useWindow ? BoxFit.contain : BoxFit.fill,
      child: SizedBox.fromSize(
        size: size,
        child: MediaQuery(
          data: _useWindow
              ? real
              : real.copyWith(
                  size: size,
                  padding: EdgeInsets.zero,
                  viewPadding: EdgeInsets.zero,
                  viewInsets: EdgeInsets.only(bottom: keyboard),
                ),
          child: widget.child,
        ),
      ),
    );
  }
}
