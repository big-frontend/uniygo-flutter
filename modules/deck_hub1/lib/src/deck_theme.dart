import 'dart:math' as math;

import 'package:biz/settings/system_ui.dart'
    if (dart.library.js_interop) 'deck_viewport_web.dart'
    show holdImmersiveMode;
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
  bool get short => bounds.maxHeight < 500;
  bool get hasRail => !short && bounds.maxWidth >= 760;
  static const double compactRailWidth = 80;
  double get railWidth => switch (bounds.maxWidth) {
    >= 1920 => 220,
    >= 1600 => 208,
    >= 1280 => 184,
    _ => compactRailWidth,
  };
  bool get showInspector => !short && bounds.maxWidth >= 1060;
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
            : bounds.maxWidth < 1120
            ? 196
            : 210) *
        scale.clamp(1, 1.5);
    final columns = math.max(1, ((width + gap) / (minWidth + gap)).floor());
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

/// 卡组页面铺满宿主分配的区域。移除系统栏和缺口的边距，保留键盘 viewInsets。
class DeckDesignCanvas extends StatefulWidget {
  const DeckDesignCanvas({super.key, required this.child});
  final Widget child;

  @override
  State<DeckDesignCanvas> createState() => _DeckDesignCanvasState();
}

class _DeckDesignCanvasState extends State<DeckDesignCanvas> {
  late final VoidCallback _release;

  @override
  void initState() {
    super.initState();
    _release = holdImmersiveMode();
  }

  @override
  void dispose() {
    _release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: DeckCenterTheme.theme,
    child: MediaQuery.removePadding(
      context: context,
      removeLeft: true,
      removeRight: true,
      removeTop: true,
      removeBottom: true,
      child: SizedBox.expand(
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
              child: widget.child,
            ),
          ),
        ),
      ),
    ),
  );
}
