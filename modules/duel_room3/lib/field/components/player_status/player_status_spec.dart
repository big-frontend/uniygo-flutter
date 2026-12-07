import 'dart:ui' show Color;

/// 玩家状态 HUD（名牌 / 中央状态条）的设计规格。
///
/// 全部尺寸来自设计稿 F00（1600×900）的像素测量，单位设计 px；
/// 组件内部只在落 3D 世界时乘换算系数（见 `util/hud.dart（HudSpace）`）。
///
/// 设计稿 `588:387`（对方）/ `588:389`（我方）是 190×34 的直角面板 +
/// 左缘 3px 实心竖条；对方品红 `#FF2E88`、我方青 `#22E6FF`。
abstract final class PlayerStatusSpec {
  // ── 名牌 ────────────────────────────────────────────────────

  /// 对方名牌：`588:387` 190×34 @ (1094, 74)。
  static const double plateW = 190;
  static const double plateH = 34;
  static const double plateOppLeft = 1094;
  static const double plateOppTop = 74;

  /// 我方名牌：`588:389` 190×34 @ (194, 762)。
  static const double plateSelfLeft = 194;
  static const double plateSelfTop = 762;

  static const double plateBarWidth = 3;
  static const double plateEdgeBase = 0.26;
  static const double plateEdgeBoost = 0.95;
  static const double plateTopEdgeAlpha = 0.40;

  /// 牌面底色：左紫 → 右藏青的横向渐变。
  static const Color plateBodyTop = Color(0xFF342345);
  static const Color plateBodyBottom = Color(0xFF172640);

  /// 对方品红 / 我方青（设计稿实测描边与文字同色）。
  static const Color oppAccent = Color(0xFFFF2E88);
  static const Color selfAccent = Color(0xFF22E6FF);

  static const double plateFontSize = 10;

  // ── 中央状态条 ──────────────────────────────────────────────

  /// `588:403` 150×22 @ (430, 770)：底部那个「当前行动方」胶囊。
  static const double centerW = 150;
  static const double centerH = 22;
  static const double centerLeft = 430;
  static const double centerTop = 770;

  // ── 右上工具栏 ──────────────────────────────────────────────

  /// `588:8312` 160×34 @ (1430, 14)：四个 34×34 方块，节距 42。
  ///
  /// 只保留节距这两个常量：右上工具栏本身是 2D Widget
  /// （`widgets/menus/hud_top_right_bar.dart`），配色与排版都在那边按
  /// 设计稿直接写，这里只作为「设计稿规格自洽性」的断言依据
  /// （见 `test/hud_3d_layout_test.dart`）。
  static const double topBarBoxSize = 34;
  static const double topBarBoxGap = 8;

  // ── 换算 ────────────────────────────────────────────────────

  /// 1 世界单位 = 多少设计 px（与 `Field3DLayout.designPxPerUnit` 同源，
  /// 但这里不 import 3D 布局，保持本文件纯常量）。
  static const double designPxPerUnit = 1600 / 7;
}
