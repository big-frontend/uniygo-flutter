/// 系统 UI 模式：整个 app 默认常驻沉浸式（隐藏状态栏 / 导航栏）。
///
/// 启动时应用一次；路由切换、前后台恢复时由观察者重新压一遍，
/// 避免弹窗 / 输入法 / 切后台之后系统把系统栏还回来。
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

bool get _supportsImmersive =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

/// 进入沉浸式：隐藏状态栏与导航栏，边缘滑动可临时唤出（sticky）。
Future<void> enterImmersiveMode() {
  if (!_supportsImmersive) return Future<void>.value();
  return SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
}

/// 应用系统 UI 模式（默认即沉浸式）。
Future<void> applySystemUi() => enterImmersiveMode();

/// 重新应用沉浸式：路由切换 / 回到前台后调用。
Future<void> reapplySystemUi() => applySystemUi();

/// 路由变化后重新应用系统 UI。
///
/// GoRouter 的观察者：弹窗/页面切换后 Android 会把导航栏还回来，
/// immersiveSticky 不会自动重放，这里补一刀。
final NavigatorObserver systemUiRouteObserver = _SystemUiRouteObserver();

class _SystemUiRouteObserver extends NavigatorObserver {
  void _reapply() => unawaited(reapplySystemUi());

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _reapply();

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _reapply();

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      _reapply();
}
