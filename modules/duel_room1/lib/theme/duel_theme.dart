import 'package:biz/widgets/card_detail_inspector.dart';
import 'package:flutter/material.dart';

/// r1（2D 决斗房间）共享主题色与详情组件 token 映射。
///
/// 只收敛跨组件复用的主色/背景/面板/文本色；卡背纹理、战斗特效等
/// 局部渐变色仍留在各自绘制文件里。
abstract final class DuelTheme {
  /// 主强调色：选中描边、可点击操作、高亮线条。
  static const Color accent = Color(0xFF00F0FF);

  /// 金色：等级/星级、警告与需要强调的数值。
  static const Color gold = Color(0xFFFFD700);

  /// 危险/负面：LP 扣除、错误提示。
  static const Color danger = Color(0xFFFF4B6E);

  /// 攻击数值粉色。
  static const Color attack = Color(0xFFFF5A94);

  /// 页面最深背景。
  static const Color background = Color(0xFF010308);

  /// 普通面板底色。
  static const Color panel = Color(0xFF0B1524);

  /// 面板描边。
  static const Color panelBorder = Color(0xFF1E3448);

  /// 半透明深色玻璃面板。
  static const Color panelGlass = Color(0xE6080E18);

  /// 次一级深色面板。
  static const Color panelHigh = Color(0xFF0D1721);

  /// 主要文本（标题/卡名）。
  static const Color textPrimary = Colors.white;

  /// 正文文本。
  static const Color textBody = Color(0xFFD7E3F2);

  /// 次要说明文本。
  static const Color textSecondary = Color(0xFF8B9BB4);

  /// 更弱的辅助文本。
  static const Color textMuted = Color(0xFF70859A);

  /// 准备/成功状态绿色。
  static const Color ready = Color(0xFF1A8C4C);

  /// 告警橙色。
  static const Color warning = Color(0xFFFFB84D);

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
