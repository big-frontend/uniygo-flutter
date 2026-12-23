import 'package:biz/theme/duel_theme.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

abstract final class DeckCenterTheme {
  static const background = DuelColors.base;
  static const panel = DuelColors.panel;
  static const panelAlt = DuelColors.surface;
  static const panelActive = DuelColors.surfaceSelected;
  static const border = DuelColors.borderSoft;
  static const cyan = DuelColors.accent;
  static const text = DuelColors.textPrimary;
  static const body = DuelColors.textBody;
  static const muted = DuelColors.textMuted;
  static const faint = DuelColors.textDim;
  static const green = Color(0xFF5FD08A);
  static const gold = DuelColors.gold;
  static const danger = Color(0xFFFF667A);

  static TextStyle textStyle(
    double size, {
    Color color = text,
    FontWeight weight = FontWeight.w400,
    double? height,
    double spacing = 0,
  }) => TextStyle(
    fontSize: size,
    fontFamily: DuelFonts.sans,
    fontFamilyFallback: DuelFonts.sansFallback,
    color: color,
    fontWeight: weight,
    height: height,
    letterSpacing: spacing,
    decoration: TextDecoration.none,
  );

  static BoxDecoration panelDecoration({
    Color color = panel,
    Color stroke = border,
    double radius = 10,
  }) => BoxDecoration(
    color: color,
    border: Border.all(color: stroke),
    borderRadius: BorderRadius.circular(radius),
  );

  static final theme = ThemeData(
    colorScheme: const ColorScheme.dark(
      primary: cyan,
      onPrimary: DuelColors.inkOnAccent,
      secondary: gold,
      surfaceContainerHighest: DuelColors.surfaceRaised,
      surfaceContainerHigh: panelAlt,
      surfaceTint: Colors.transparent,
      surface: panel,
      onSurface: text,
      outline: border,
      error: danger,
    ),
    scaffoldBackgroundColor: background,
    dialogTheme: DialogThemeData(
      backgroundColor: panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: DuelColors.borderPanel),
      ),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: cyan,
      selectionColor: cyan.withValues(alpha: .28),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(cyan.withValues(alpha: .45)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: textStyle(14, weight: FontWeight.w700),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: DuelColors.field,
      isDense: true,
      hintStyle: textStyle(13, color: muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: border),
      ),
    ),
  );
}

/// 用局部约束计算密度，分屏、浏览器缩放与窗口拖动共用同一套规则。
class DeckLayout {
  const DeckLayout(this.bounds);
  final BoxConstraints bounds;
  bool get narrow => bounds.maxWidth < 600;
  bool get short => bounds.maxHeight < 460;
  bool get rail => bounds.maxWidth >= 1100 && !short;
  double get inset => narrow
      ? 12
      : short
      ? 16
      : 24;
  double get gap => narrow
      ? 10
      : short
      ? 12
      : 16;

  SliverGridDelegate grid(BuildContext context) {
    final width = bounds.maxWidth - 2 * inset;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final minWidth =
        (narrow
            ? 150
            : short
            ? 184
            : 210) *
        scale.clamp(1, 1.5);
    final columns = ((width + gap) / (minWidth + gap)).floor().clamp(1, 7);
    final cover = short
        ? 96.0
        : narrow
        ? 116.0
        : 142.0;
    return SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: columns,
      crossAxisSpacing: gap,
      mainAxisSpacing: gap,
      mainAxisExtent: cover + 36 + 40 * scale,
    );
  }
}

/// 只限制超宽窗口的阅读宽度，保留原生逻辑像素和系统文字缩放。
class DeckDesignCanvas extends StatelessWidget {
  const DeckDesignCanvas({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Theme(
    data: DeckCenterTheme.theme,
    child: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: 1680,
            minHeight: double.infinity,
          ),
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(
              dragDevices: {
                ...ScrollConfiguration.of(context).dragDevices,
                PointerDeviceKind.mouse,
              },
            ),
            child: Material(
              color: DeckCenterTheme.background,
              child: Ink(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      DuelColors.baseTop,
                      DuelColors.baseMid,
                      DuelColors.base,
                    ],
                  ),
                ),
                child: child,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
