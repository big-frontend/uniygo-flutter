/// 全局设置页：由宿主在路由表注册到 [Routes.settings]，
/// 其他模块通过 `context.push(Routes.settings)` 打开，无需依赖设置模块。
library;

import 'package:biz/route.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'ygo_settings_dialog.dart';

/// 全局设置页（透明路由，保留下方页面并叠加设置弹窗）。
class YgoSettingsPage extends StatelessWidget {
  const YgoSettingsPage({super.key, this.onOpenPreview});

  /// 画面页的 2D/3D 场景预览入口；不传时使用宿主路由表里的预览路由。
  final void Function(bool is3d)? onOpenPreview;

  @override
  Widget build(BuildContext context) {
    final router = GoRouter.of(context);
    return Material(
      type: MaterialType.transparency,
      child: SizedBox.expand(
        child: FittedBox(
          fit: BoxFit.fill,
          child: SizedBox(
            width: 844,
            height: 390,
            child: YgoSettingsDialog(
              onOpenPreview:
                  onOpenPreview ??
                  (is3d) => router.pushReplacement(
                    is3d ? Routes.duelRoom3Preview : Routes.duelRoomPreview,
                  ),
            ),
          ),
        ),
      ),
    );
  }
}
