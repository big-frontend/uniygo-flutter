import 'package:flutter/material.dart';
import '../models/hud_action.dart';
import '../models/hud_phase.dart';

// ───────────────────────── 右上工具栏 ─────────────────────────

/// 设计稿里的四个装饰图标（调用方没注入动作时用它占位）。
const List<IconData> _decorIcons = [
  Icons.menu,
  Icons.grid_view,
  Icons.hexagon_outlined,
  Icons.fullscreen,
];

class HudTopRightBar extends StatelessWidget {
  const HudTopRightBar({
    super.key,
    required this.s,
    required this.turn,
    required this.phase,
    required this.timer,
    required this.actions,
  });

  final double s;
  final int turn;
  final HudPhase phase;
  final String timer;
  final List<HudAction> actions;

  /// 设计稿方块：34×34、节距 42（间距 8）。圆角 8 是烘在 VECTOR 路径
  /// 里的（API 的 `cornerRadius` 报 0，但实拍四角是圆的）。
  static const double _boxSize = 34;
  static const double _boxGap = 8;

  /// 文字比方块中心高 6.5px：设计稿文字盒 y=18..36（中心 27），方块
  /// y=14..48（中心 31），实测字身中心 24.5。行内用 `bottom` 内边距
  /// 抬起，位移量是它的**一半**。
  static const double _textRise = 6.5;

  Widget _box(Widget child) => Container(
    width: _boxSize * s,
    height: _boxSize * s,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      // 设计稿：方块里面比场地底色**亮**一档（实拍 (24,61,98) 对
      // 背景 (23,32,61)），不是早期理解的「与背景同色只留描边」。
      color: const Color(0xFF183D62),
      border: Border.all(
        color: const Color(0xFF22E6FF).withValues(alpha: 0.22),
        width: 1 * s,
      ),
      borderRadius: BorderRadius.circular(8 * s),
    ),
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    // 设计稿实测满亮 (255,200,87)，是整块 HUD 里唯一的暖色，用来把
    // 「现在轮到谁」从满屏青紫里拎出来。
    const amber = Color(0xFFFFC857);
    const idleIcon = Color(0xFF8FB3C4);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Padding(
          padding: EdgeInsets.only(bottom: _textRise * 2 * s),
          child: Text(
            // 设计稿里 `/` 两侧各有 3 个空格（等宽字排版留白）。
            'TURN ${turn.toString().padLeft(2, '0')}  /  ${phase.code}  /  $timer',
            style: TextStyle(
              fontSize: 11 * s,
              height: 1,
              color: amber,
              fontFamily: 'monospace',
              fontWeight: FontWeight.w700,
              letterSpacing: 0.3 * s,
            ),
          ),
        ),
        // 间距由每个方块自己的 left 提供，这里不再额外留白。
        if (actions.isEmpty)
          for (final icon in _decorIcons)
            Padding(
              padding: EdgeInsets.only(left: _boxGap * s),
              child: _box(Icon(icon, size: 17 * s, color: idleIcon)),
            )
        else
          for (final action in actions)
            Padding(
              padding: EdgeInsets.only(left: _boxGap * s),
              child: Tooltip(
                message: action.tooltip,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: action.onTap,
                  child: _box(
                    Icon(
                      action.icon,
                      size: 17 * s,
                      color: action.color ?? idleIcon,
                    ),
                  ),
                ),
              ),
            ),
      ],
    );
  }
}
