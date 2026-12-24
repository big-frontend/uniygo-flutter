import 'package:flutter/material.dart';

abstract final class ToolsTheme {
  static const Color aqua = Color(0xFF69E5EA);
  static const brass = Color(0xFFB08B52);
  static const caption = TextStyle(
    color: gold,
    fontWeight: FontWeight.w700,
    letterSpacing: 3,
    fontSize: 11,
    height: 1.3,
  );
  static const display = TextStyle(
    fontFamily: 'Georgia',
    fontFamilyFallback: ['Songti SC', 'Noto Serif CJK SC', 'serif'],
    fontWeight: FontWeight.bold,
    color: ivory,
    letterSpacing: 2,
    height: 1.18,
  );
  static const Color gold = Color(0xFFF3CF8B);
  static const ivory = Color(0xFFFFF1D4);
  static const Color panel = Color(0xFF0A1929);
  static const Color panelBorder = Color(0xFF284256);
  static const Color panelGlass = Color(0xF4081422);
  static const Color panelHigh = Color(0xFF102338);
  static const rose = Color(0xFFFF9291);
  static const Color textMuted = Color(0xFF829BB0);
  static const Color textSecondary = Color(0xFFA0B6C9);
}
