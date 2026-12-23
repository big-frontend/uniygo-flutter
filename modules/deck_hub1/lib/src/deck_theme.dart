import 'package:flutter/material.dart';

/// 卡组中心（Ardot 9:4）共用色板与基础样式。
abstract final class DeckCenterTheme {
  static const background = Color(0xFF050812);
  static const panel = Color(0xFF09131F);
  static const panelAlt = Color(0xFF0B1927);
  static const panelActive = Color(0xFF0B2634);
  static const border = Color(0xFF183047);
  static const cyan = Color(0xFF37E2FF);
  static const text = Color(0xFFEAF2FF);
  static const body = Color(0xFFC8D2E0);
  static const muted = Color(0xFF8A93A8);
  static const faint = Color(0xFF526174);
  static const green = Color(0xFF5FD08A);
  static const gold = Color(0xFFFFD75A);
  static const danger = Color(0xFFFF667A);

  static TextStyle textStyle(
    double size, {
    Color color = text,
    FontWeight weight = FontWeight.w400,
    double? height,
    double spacing = 0,
  }) => TextStyle(
    fontSize: size,
    color: color,
    fontWeight: weight,
    height: height,
    letterSpacing: spacing,
    decoration: TextDecoration.none,
  );

  static BoxDecoration panelDecoration({
    Color color = panel,
    Color stroke = border,
    double radius = 2,
  }) => BoxDecoration(
    color: color,
    border: Border.all(color: stroke),
    borderRadius: BorderRadius.circular(radius),
  );
}

/// 固定 844×390 画布，在任意横屏视口中等比缩放。
class DeckDesignCanvas extends StatelessWidget {
  const DeckDesignCanvas({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: DeckCenterTheme.background,
    child: SizedBox.expand(
      child: FittedBox(
        fit: BoxFit.fill,
        child: SizedBox(width: 844, height: 390, child: child),
      ),
    ),
  );
}
