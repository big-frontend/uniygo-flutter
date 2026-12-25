import 'package:flutter/material.dart';
import 'package:biz/widgets/card_detail_inspector.dart';

import 'cyber_palette.dart';

/// 房间和场内浮层共用的星盘色板。
abstract final class HudTheme {
  static const Color bgDeep = CyberPalette.voidBlack;
  static const Color panelBg = CyberPalette.panelBg;
  static const Color panelBorder = CyberPalette.panelBorder;
  static const Color cyan = CyberPalette.cyan;
  static const Color cyanDim = CyberPalette.cyanDim;
  static const Color gold = CyberPalette.gold;
  static const Color danger = CyberPalette.danger;
  static const Color heal = CyberPalette.heal;
  static const Color textPrimary = CyberPalette.textPrimary;
  static const Color textSecondary = CyberPalette.textSecondary;

  /// 切角感面板：细线框 + 青色微光外发光 + 深色投影。
  static BoxDecoration panel({double radius = 4}) => BoxDecoration(
    gradient: const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xfa1c2b45), Color(0xf4070e21), Color(0xfa10182d)],
    ),
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: panelBorder),
    boxShadow: const [
      BoxShadow(color: Color(0x184e8cd3), blurRadius: 10, spreadRadius: 0.5),
      BoxShadow(color: Color(0x99000000), blurRadius: 14),
    ],
  );

  static BoxDecoration glowPanel({Color glow = cyan, double radius = 4}) =>
      BoxDecoration(
        color: panelBg,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: glow.withValues(alpha: 0.7)),
        boxShadow: [
          BoxShadow(color: glow.withValues(alpha: 0.25), blurRadius: 16),
          const BoxShadow(color: Color(0x66000000), blurRadius: 10),
        ],
      );

  static const TextStyle title = TextStyle(
    color: textPrimary,
    fontSize: 15,
    fontWeight: FontWeight.w800,
    letterSpacing: 1.1,
  );

  static const TextStyle body = TextStyle(
    color: textPrimary,
    fontSize: 13,
    letterSpacing: 0.3,
  );

  static const TextStyle caption = TextStyle(
    color: textSecondary,
    fontSize: 11,
    letterSpacing: 0.6,
  );

  /// 统一 CardDetailInspector 在 3D HUD 里的主题 token 映射。
  static const cardDetailInspectorStyle = CardDetailInspectorStyle(
    accent: cyan,
    gold: gold,
    textPrimary: textPrimary,
    textSecondary: textSecondary,
    attackColor: gold,
    danger: danger,
    panel: panelBg,
    panelBorder: panelBorder,
    radius: 14,
    glow: false,
    sectionGap: 8,
    chipGap: 4,
    nameFontSize: 13,
    headerFontSize: 11,
  );
}
