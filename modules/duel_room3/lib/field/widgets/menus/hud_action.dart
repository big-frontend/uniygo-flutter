import 'package:flutter/widgets.dart';

/// 右上角那排方块按钮的一项。
///
/// 设计稿里这四个方块是**装饰性图标**；正式对局要的是可点的菜单 / 阶段
/// 操作 / 日志 / 投降，所以「画成方块 + 命中区」由 HUD 层负责，调用方
/// 只描述图标、提示与动作，尺寸与描边自动跟设计稿一致。
class HudAction {
  const HudAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  /// 图标色。为空时用设计稿的灰蓝 (`#4A7396`)。
  final Color? color;
}
