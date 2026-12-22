import 'package:biz/widgets/card_detail_inspector.dart';
import 'package:flutter/material.dart';

/// r1（2D 决斗房间）共享主题色与详情组件 token 映射。
///
/// 只收敛跨组件复用的主色/背景/面板/文本色；卡背纹理、战斗特效等
/// 局部渐变色仍留在各自绘制文件里。
abstract final class DuelTheme {
  static const rose = Color(0xFFFF9291);
  static const ivory = Color(0xFFFFF1D4);
  static const brass = Color(0xFFB08B52);
  static const display = TextStyle(
    fontFamily: 'Georgia',
    fontFamilyFallback: ['Songti SC', 'Noto Serif CJK SC', 'serif'],
    fontWeight: FontWeight.bold,
    color: ivory,
    letterSpacing: 2,
    height: 1.18,
  );
  static const caption = TextStyle(
    color: gold,
    fontWeight: FontWeight.w700,
    letterSpacing: 3,
    fontSize: 11,
    height: 1.3,
  );

  /// 主强调色：选中描边、可点击操作、高亮线条。
  static const Color accent = Color(0xFF00F0FF);

  /// 阵营配色与更醒目的卡片选中描边分开。
  static const Color aqua = Color(0xFF69E5EA);

  /// 金色：等级/星级、警告与需要强调的数值。
  static const Color gold = Color(0xFFF3CF8B);

  /// 危险/负面：LP 扣除、错误提示。
  static const Color danger = Color(0xFFFF8191);

  /// 攻击数值粉色。
  static const Color attack = Color(0xFFFF5A94);

  /// 页面最深背景。
  static const Color background = Color(0xFF040C16);

  /// 普通面板底色。
  static const Color panel = Color(0xFF0A1929);

  /// 面板描边。
  static const Color panelBorder = Color(0xFF284256);

  /// 半透明深色玻璃面板。
  static const Color panelGlass = Color(0xF4081422);

  /// 次一级深色面板。
  static const Color panelHigh = Color(0xFF102338);

  /// 主要文本（标题/卡名）。
  static const Color textPrimary = Colors.white;

  /// 正文文本。
  static const Color textBody = Color(0xFFDCEAF4);

  /// 次要说明文本。
  static const Color textSecondary = Color(0xFFA0B6C9);

  /// 更弱的辅助文本。
  static const Color textMuted = Color(0xFF829BB0);

  /// 准备/成功状态绿色。
  static const Color ready = Color(0xFF74E9BC);

  /// 告警橙色。
  static const Color warning = Color(0xFFFFB84D);

  // Keep dialogs within this room legible even when the host uses a light theme.
  static ThemeData roomTheme(ThemeData app) => app.copyWith(
    colorScheme: const ColorScheme.dark(
      primary: gold,
      onPrimary: background,
      secondary: accent,
      surface: panel,
      onSurface: textBody,
      error: danger,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: panel,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: display.copyWith(fontSize: 22),
      contentTextStyle: const TextStyle(
        color: textBody,
        fontSize: 15,
        height: 1.6,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: brass),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: gold),
    ),
  );

  /// 统一 [CardDetailInspector] 在 r1 的主题 token 映射。
  static const cardDetailInspectorStyle = CardDetailInspectorStyle(
    accent: accent,
    gold: gold,
    textPrimary: textPrimary,
    textSecondary: textSecondary,
    attackColor: attack,
    danger: danger,
    panel: panel,
    panelBorder: panelBorder,
    radius: 12,
    glow: false,
    sectionGap: 14,
  );
}
