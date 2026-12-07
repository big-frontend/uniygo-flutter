import 'package:flutter/material.dart';

import 'hud_action.dart';

// ───────────────────────── 右上工具栏 ─────────────────────────

/// 设计稿里的四个装饰图标（调用方没注入动作时用它占位）。
const List<IconData> _decorIcons = [
  Icons.menu,
  Icons.grid_view,
  Icons.hexagon_outlined,
  Icons.fullscreen,
];

/// 设计稿 `588:8312` 的右上角方块工具栏。
///
/// **外观没有现成组件**：34×34、圆角 8、节距 42（间隙 8）、青色描边
/// 0.22 透明度、图标 17——这套是设计 token，MD 里没有对应形态。
/// 但**行为可以全部交给 [IconButton]**：语义（button）、焦点环与键盘
/// 激活、hover/pressed 状态层、水波纹、禁用态、tooltip 都是它自带的，
/// 自己用 `GestureDetector` 反而要一项项补，还容易漏掉无障碍语义。
///
/// 外观通过 `IconButton.styleFrom` 喂进去：`fixedSize` + `padding: 0` +
/// `tapTargetSize: shrinkWrap` 把 MD 默认的 48dp 热区收成 34，节距才
/// 不会从 42 变成 56。
class HudTopRightBar extends StatelessWidget {
  const HudTopRightBar({super.key, required this.s, required this.actions});

  final double s;
  final List<HudAction> actions;

  /// 设计稿方块：34×34、节距 42（间距 8）。圆角 8 是烘在 VECTOR 路径
  /// 里的（API 的 `cornerRadius` 报 0，但实拍四角是圆的）。
  static const double _boxSize = 34;
  static const double _boxGap = 8;
  static const double _iconSize = 17;

  /// 方块里面比场地底色**亮**一档（实拍 (24,61,98) 对背景 (23,32,61)），
  /// 不是早期理解的「与背景同色只留描边」。
  static const Color _fill = Color(0xFF183D62);
  static const Color _edge = Color(0xFF22E6FF);

  /// 设计稿实测满亮 (255,200,87) 是整块 HUD 里唯一的暖色，用来把
  /// 「现在轮到谁」从满屏青紫里拎出来；这里只取常态的灰蓝。
  static const Color _idleIcon = Color(0xFF8FB3C4);

  ButtonStyle _style(double s, Color? iconColor) => IconButton.styleFrom(
    fixedSize: Size.square(_boxSize * s),
    minimumSize: Size.square(_boxSize * s),
    maximumSize: Size.square(_boxSize * s),
    padding: EdgeInsets.zero,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    backgroundColor: _fill,
    foregroundColor: iconColor ?? _idleIcon,
    // 装饰占位不接动作，用禁用态画；颜色与常态一致，观感不变。
    disabledBackgroundColor: _fill,
    disabledForegroundColor: _idleIcon,
    side: BorderSide(color: _edge.withValues(alpha: 0.22), width: 1 * s),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8 * s)),
    // 默认 state layer 是主题色（M3 紫），和赛博配色打架；换青色低透明。
    overlayColor: _edge.withValues(alpha: 0.12),
  );

  Widget _button({
    required IconData icon,
    required double s,
    String? tooltip,
    Color? color,
    VoidCallback? onTap,
  }) => IconButton(
    onPressed: onTap,
    tooltip: tooltip,
    icon: Icon(icon, size: _iconSize * s),
    style: _style(s, color),
  );

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // 间距由每个方块自己的 left 提供，这里不再额外留白。
        if (actions.isEmpty)
          for (final icon in _decorIcons)
            Padding(
              padding: EdgeInsets.only(left: _boxGap * s),
              child: _button(icon: icon, s: s),
            )
        else
          for (final action in actions)
            Padding(
              padding: EdgeInsets.only(left: _boxGap * s),
              child: _button(
                icon: action.icon,
                tooltip: action.tooltip,
                color: action.color,
                onTap: action.onTap,
                s: s,
              ),
            ),
      ],
    );
  }
}
