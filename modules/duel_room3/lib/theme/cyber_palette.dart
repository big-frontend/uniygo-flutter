import 'dart:ui' show Color;

/// 赛博朋克皮肤色板（纯常量，HUD 与 3D 场景共用）。
///
/// 主色沿用 Ardot 设计稿「uniygopro · 六屏界面」的深黑蓝 + 亮青
/// (#22E6FF)，叠加品红 / 紫 / 酸绿霓虹作为第二强调。经典皮肤（关闭
/// 「赛博演出增强层」时）的回落色也集中放在这里，避免散落在各组件里。
abstract final class CyberPalette {
  /// 背景：近黑深蓝（比经典 #05070F 更冷更暗）。
  static const Color voidBlack = Color(0xFF03060E);
  static const Color deepNavy = Color(0xFF080C1C);
  static const Color panelBg = Color(0xE60B0A1C);
  static const Color panelBorder = Color(0xFF2B2A63);

  /// 主强调：亮青。
  static const Color cyan = Color(0xFF22E6FF);
  static const Color cyanDim = Color(0xFF0E6A86);
  static const Color cyanDeep = Color(0xFF0A2E3C);

  /// 第二强调：品红 / 紫 / 酸绿。
  static const Color magenta = Color(0xFFFF2D95);
  static const Color magentaDim = Color(0xFF7A1550);
  static const Color violet = Color(0xFF8B4DFF);
  static const Color acid = Color(0xFFB4FF39);

  /// 语义色（HUD 里 gold 常被当作「对方 / 连锁」的第二语义色，
  /// 赛博皮肤下用品红，变量名沿用以免破坏大量 const 引用）。
  static const Color gold = Color(0xFFFF2D95);
  static const Color danger = Color(0xFFFF3B5C);
  static const Color heal = Color(0xFFB4FF39);
  static const Color textPrimary = Color(0xFFEAF6FF);
  static const Color textSecondary = Color(0xFF7E8CA8);

  /// 3D 场景专用：光束 / 命中 / 网格。
  static const Color beam = Color(0xFF7DF9FF);
  static const Color impact = Color(0xFFFF5C9E);
  static const Color gridLine = Color(0xFF1B6C86);
  static const Color gridAccent = Color(0xFF8E2270);

  /// 决斗场地（设计稿 F00 / F14）：5 行 × 7 列世界等宽梯形场。
  /// 行色按设计稿取色：对方魔陷品红、对方怪兽紫、EMZ 酸绿、
  /// 我方怪兽青、我方魔陷品红。
  ///
  /// 设计稿 F00 的关键事实：**场地是平的**——亮度差几乎全部来自一层
  /// 全局暗角（中心 (19,46,75)，四角 (8,25,39)），卡位只比地板亮 8%
  /// （格内 (20,45,73) vs 缝隙 (16,41,69)），靠霓虹描边读形状。所以
  /// 只有一档地板色 + 一格渐变，没有「卡位填充 / 侧区填充」两档色。
  static const Color fieldFloor = Color(0xFF132E4B);
  static const Color fieldFloorEdge = Color(0xFF081927);
  static const Color fieldLine = Color(0xFF22E6FF);
  static const Color fieldRowOppSt = Color(0xFFFF2E88);
  static const Color fieldRowOppM = Color(0xFFA35BFF);
  static const Color fieldRowEmz = Color(0xFFD7FF3E);
  static const Color fieldRowSelfM = Color(0xFF22E6FF);
  static const Color fieldRowSelfSt = Color(0xFFFF2E88);

  /// 侧区面板边框（F00 实测，**按用途取色、不分敌我**）：
  /// 卡组/额外卡组暗蓝灰、墓地/除外中紫、场地卡青。
  /// 例：对方墓地 #6950C0、我方墓地 #6950C0（同色）；
  /// 对方场地卡 #1C9AB7、我方场地卡 #1C9AB7。
  static const Color fieldSideDeck = Color(0xFF365066);
  static const Color fieldSidePanel = Color(0xFF6950C0);
  static const Color fieldSideField = Color(0xFF1C9AB7);
  static const Color fieldText = Color(0xFFDCEFFA);
  static const Color fieldTextDim = Color(0xFF6F93A6);

  /// 经典皮肤回落色。
  static const Color classicCyan = Color(0xFF37E2FF);
  static const Color classicCyanDim = Color(0xFF1B7FA8);
  static const Color classicHeal = Color(0xFF7CFF6B);
  static const Color classicDanger = Color(0xFFFF5A5A);
  static const Color classicBeam = Color(0xFF9FE8FF);
  static const Color classicImpact = Color(0xFFFFB347);
}
