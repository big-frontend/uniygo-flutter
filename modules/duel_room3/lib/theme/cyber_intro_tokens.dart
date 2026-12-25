import 'package:flutter/material.dart';

import 'cyber_palette.dart';

/// 房间主题色与本页的尺寸、字阶。
abstract final class CyberIntroTokens {
  // ── 底色 ──
  static const Color bg = Color(0xFF05070F);

  // ── 主强调：亮青 ──
  static const Color cyan = CyberPalette.cyan;

  // ── 第二强调：绯红（对手 / 错位层） ──
  static const Color magenta = CyberPalette.magenta;

  // ── 第三强调：金色（阶段推进 / 进度完成） ──
  static const Color acid = CyberPalette.gold;

  // ── 文字 ──
  static const Color textPrimary = Color(0xFFEAF2FF);
  static const Color textSecondary = Color(0xFF9FC3D8);
  static const Color textMuted = Color(0xFF6F93A6);
  static const Color textDim = Color(0xff90a4bf);
  static const Color textFaint = Color(0xFF3F6478);

  // ── 分隔线 / 槽 ──
  static const Color rule = Color(0xff6b819e);
  static const Color slot = Color(0xFF16263A);

  // ── 字体 ──
  /// 英文大字（LINK / DUEL FIELD / VS / DRAW）。
  /// 设计稿用的是几何无衬线（宽字重 + 大字号 + 紧字距）。
  static const String displayFamily = 'Orbitron';

  /// 中文与读数。
  static const String uiFamily = 'Noto Sans SC';

  /// 读数 / 传输日志用等宽。
  static const String monoFamily = 'JetBrains Mono';

  /// 错位大字的位移（设计稿：主层 (0,0)，青层 (-4,-3)，绯红层 (+4,+3)）。
  static const Offset cyanGhostOffset = Offset(-4, -3);
  static const Offset magentaGhostOffset = Offset(4, 3);
}
