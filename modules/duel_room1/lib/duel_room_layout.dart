import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// 按可用窗口分档，Web 和原生共用。场地保留统一世界单位。
enum DuelViewport {
  phone(Size(844, 390), 3, .62, 212),
  tablet(Size(1180, 820), 4, .94, 320),
  desktop(Size(1920, 1080), 4, 1.32, 520);

  const DuelViewport(this.base, this.columns, this.density, this.panelWidth);
  final Size base;
  final int columns;
  final double density;
  final double panelWidth;

  static DuelViewport forSize(Size size) =>
      size.height < 540 || size.width < 960
      ? phone
      : size.width < 1440
      ? tablet
      : desktop;

  double fit(Size size) =>
      math.min(size.width / base.width, size.height / base.height);
}

@immutable
class DuelRoomLayoutSpec {
  const DuelRoomLayoutSpec._({
    required this.viewport,
    required this.safePadding,
    required this.safeRect,
    required this.scale,
    required this.slackX,
    required this.slackY,
    required this.pagePadding,
    required this.dialogMaxSize,
    required this.dockedPanelWidth,
    required this.gridColumns,
    required this.handScale,
    required this.fieldHudInset,
    required this.statusScale,
  });

  /// 桌面基准设计尺寸（单基准坐标系）。
  static const Size designSize = Size(1920, 1080);
  static const double designWidth = 1920;
  static const double designHeight = 1080;

  /// 可读性密度下限：scale 低于该值时，HUD 字号/间距/弹窗不再继续缩小，
  /// 避免手机横屏（scale≈0.35）出现 6pt 正文和 16pt 热区。
  static const double minDensityScale = 0.7;

  final Size viewport;
  final EdgeInsets safePadding;
  final Rect safeRect;

  /// 统一缩放系数 = min(宽比, 高比)，保证 1920×1080 基准内容永不溢出。
  final double scale;

  /// 横向富余 = 安全区宽 - 1920*scale（≥0）；交给左右边缘 HUD 与背景铺满。
  final double slackX;

  /// 纵向富余 = 安全区高 - 1080*scale（≥0）；对称分给上下 HUD 带。
  final double slackY;

  /// 页面外边距（基准 18）。
  final double pagePadding;
  final Size dialogMaxSize;
  final double dockedPanelWidth;
  final int gridColumns;

  /// 手牌/名牌局部缩放（设计基准 64×90、名牌 158×72）。
  final double handScale;

  /// 舞台上下 HUD 预留高度（每侧，逻辑像素）。
  final double fieldHudInset;

  /// 双方玩家名牌（LP 芯片）缩放。
  final double statusScale;

  double get minimumTapExtent => 44;
  double get topHudHeight => 52 * scale;

  /// 卡详情抽屉/阶段提示等使用的底部手牌栏占位。
  double get handBarHeight => fieldHudInset;

  double get panelGap => pagePadding;

  // ── 桌面基线等比缩放后的设计值 ──

  /// 手牌卡高（设计基准 90，桌面 1080 下实际 151.2）。
  double get handCardHeight => 90.0 * handScale;

  /// 手牌卡宽（设计基准 64）。
  double get handCardWidth => 64.0 * handScale;

  DuelViewport get profile => DuelViewport.forSize(safeRect.size);
  double get profileScale => safeRect.isEmpty ? 1 : profile.fit(safeRect.size);
  double get uiScale => profile.density * profileScale;

  // 仅扩展列中心距，卡片、计时器、轨道保持原始宽高比。
  double get columnStretch {
    if (safeRect.isEmpty || profile == DuelViewport.desktop) return 1;
    final ratio = safeRect.width / safeRect.height;
    return profile == DuelViewport.phone
        ? (ratio / 1.72).clamp(1.0, 1.28)
        : (ratio / 1.4).clamp(1.0, 1.10);
  }

  double get selectorButtonHeight => (44 * uiScale).clamp(32.0, 60.0);
  double get selectorButtonWidth => (100 * uiScale).clamp(76.0, 150.0);

  /// 常驻工具的 48px 按钮在小屏上保留至少 36 个逻辑像素。
  double get toolbarScale => math.max(.75, scale);
  double get actionScale => switch (profile) {
    DuelViewport.phone => (.70 * profileScale).clamp(.60, .85),
    DuelViewport.tablet => (.94 * profileScale).clamp(.75, 1.15),
    DuelViewport.desktop => 1.32 * scale,
  };

  /// 龙纹贴近左右边缘。宽屏的额外空间留在龙纹与棋盘之间。
  Offset crestCenter({required bool right}) {
    final inset = 240 * scale;
    return Offset(right ? viewport.width - inset : inset, viewport.height / 2);
  }

  /// 字号：基准字号 × HUD 缩放；传入 [min] 时不低于该物理可读下限。
  double scaledFont(double base, {double min = 0}) {
    final value = base * uiScale;
    return value < min ? min : value;
  }

  // ── 舞台外层页面（等候室 / 猜拳 / 选先后攻 / 换备）──
  // 纯 UI 页面（无固定世界坐标），密度按 [stageScale] 缩放并受可读下限保护。

  /// 外层页面密度缩放：桌面 1080 为 1.0，小屏保底 [minDensityScale]。
  double get stageScale => math.max(scale, minDensityScale);

  /// 外层页面内容宽度：横向铺满安全区（左右不留边）。
  double get stageMaxWidth => double.infinity;

  /// 页面标题字号（基准 48）。
  double get stageTitleSize => 48 * stageScale;

  /// 页面左右安全边距（基准 40）。
  double get stageInset => 40 * stageScale;

  /// 面板内边距（基准 30）。
  double get stagePanelPadding => 30 * stageScale;

  /// 页面区块间距（基准 22）。
  double get stageSectionGap => 22 * stageScale;

  /// 外层页面正文/控件字号倍率（基准 1.16）。
  double get stageBodyScale => 1.16 * stageScale;

  // ── Hybrid Layout 边缘锚点（位置锚定实际屏幕边缘，尺寸按 scale）──

  /// 核心战场可用舞台：安全区上下各让出 HUD 带，左右铺满。
  ///
  /// 纵向富余（16:10 / 4:3 等由宽度决定缩放的屏幕）对称并入上下 HUD 带，
  /// 让棋盘与 HUD 保持桌面同比例的相对大小，而不是把棋盘拉大到超出比例。
  Rect get stageRect {
    final band = math.min(
      fieldHudInset + slackY / 2,
      math.max(0.0, safeRect.height / 2 - 1),
    );
    return Rect.fromLTRB(
      safeRect.left,
      safeRect.top + band,
      safeRect.right,
      safeRect.bottom - band,
    );
  }

  /// 固定设计尺寸 [designSize] 在 [stageRect] 内 aspect-fit 居中的结果。
  Rect coreContentRect(Size designSize) {
    if (designSize.width <= 0 || designSize.height <= 0) return stageRect;
    final stage = stageRect;
    final factor = math.min(
      stage.width / designSize.width,
      stage.height / designSize.height,
    );
    return Rect.fromCenter(
      center: stage.center,
      width: designSize.width * factor,
      height: designSize.height * factor,
    );
  }

  Rect get topEdgeAnchor => Rect.fromLTRB(
    safeRect.left,
    safeRect.top,
    safeRect.right,
    safeRect.top + fieldHudInset,
  );

  Rect get bottomEdgeAnchor => Rect.fromLTRB(
    safeRect.left,
    safeRect.bottom - fieldHudInset,
    safeRect.right,
    safeRect.bottom,
  );

  /// 左侧边缘竖栏锚点（卡详情抽屉）：顶部贴安全区，底部让出 HUD 带。
  Rect leftEdgeAnchor(double width) => Rect.fromLTRB(
    safeRect.left + panelGap,
    safeRect.top + panelGap,
    safeRect.left + panelGap + width,
    math.max(safeRect.top + panelGap, stageRect.bottom - panelGap),
  );

  /// 右侧边缘竖栏锚点（停靠面板）：位于核心舞台上下带内。
  Rect get rightEdgeAnchor {
    final top = stageRect.top + panelGap;
    final bottom = stageRect.bottom - panelGap;
    final right = safeRect.right - panelGap;
    return Rect.fromLTRB(
      right - dockedPanelWidth,
      top,
      right,
      math.max(top, bottom),
    );
  }

  int get dockedGridColumns => profile.columns;

  factory DuelRoomLayoutSpec.resolve(Size viewport, EdgeInsets padding) {
    final width = viewport.width.isFinite && viewport.width > 0
        ? viewport.width
        : 0.0;
    final height = viewport.height.isFinite && viewport.height > 0
        ? viewport.height
        : 0.0;
    final left = padding.left.clamp(0.0, width).toDouble();
    final top = padding.top.clamp(0.0, height).toDouble();
    final right = padding.right
        .clamp(0.0, math.max(0.0, width - left))
        .toDouble();
    final bottom = padding.bottom
        .clamp(0.0, math.max(0.0, height - top))
        .toDouble();
    final safe = Rect.fromLTRB(left, top, width - right, height - bottom);

    // scale = min(宽比, 高比)：16:9 及更宽由屏高决定（沿用桌面基准），
    // 16:10 / 3:2 / 4:3 由屏宽决定，彻底消除横向溢出。
    final fitW = safe.width > 0 && safe.width.isFinite
        ? safe.width / designWidth
        : double.infinity;
    final fitH = safe.height > 0 && safe.height.isFinite
        ? safe.height / designHeight
        : double.infinity;
    final rawScale = math.min(fitW, fitH);
    final scale = rawScale.isFinite && rawScale > 0 ? rawScale : 1.0;
    final slackX = math.max(0.0, safe.width - designWidth * scale);
    final slackY = math.max(0.0, safe.height - designHeight * scale);
    final gap = 18.0 * scale;
    final available = math.max(0.0, safe.width - 2 * gap);
    final profile = DuelViewport.forSize(safe.size);
    final dock = math.min(
      profile.panelWidth * profile.fit(safe.size),
      available,
    );

    // 桌面 1080 基准：手牌高 151.2（屏高 14%）、名牌 1.3 倍、HUD 预留 124。
    final handHeight = 151.2 * scale;
    final handScale = handHeight / 90.0;
    final statusScale = 1.3 * scale;
    final fieldHudInset = handHeight * .82;

    return DuelRoomLayoutSpec._(
      viewport: viewport,
      safePadding: EdgeInsets.fromLTRB(
        left,
        top,
        math.max(0.0, width - safe.right),
        math.max(0.0, height - safe.bottom),
      ),
      safeRect: safe,
      scale: scale,
      slackX: slackX,
      slackY: slackY,
      pagePadding: gap,
      dialogMaxSize: Size(
        math.min(860.0 * scale, safe.width),
        math.min(764.0 * scale, safe.height),
      ),
      dockedPanelWidth: dock,
      gridColumns: 5,
      handScale: handScale,
      fieldHudInset: fieldHudInset,
      statusScale: statusScale,
    );
  }

  /// 独立组件和旧测试未注入房间布局时使用的桌面基准（1920×1080，scale=1）。
  static const DuelRoomLayoutSpec fixed = DuelRoomLayoutSpec._(
    viewport: Size(1920, 1080),
    safePadding: EdgeInsets.zero,
    safeRect: Rect.fromLTWH(0, 0, 1920, 1080),
    scale: 1.0,
    slackX: 0,
    slackY: 0,
    pagePadding: 18,
    dialogMaxSize: Size(860, 764),
    dockedPanelWidth: 520,
    gridColumns: 5,
    handScale: 1.68,
    fieldHudInset: 123.984,
    statusScale: 1.3,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DuelRoomLayoutSpec &&
          viewport == other.viewport &&
          safePadding == other.safePadding &&
          safeRect == other.safeRect &&
          scale == other.scale &&
          slackX == other.slackX &&
          slackY == other.slackY &&
          pagePadding == other.pagePadding &&
          dialogMaxSize == other.dialogMaxSize &&
          dockedPanelWidth == other.dockedPanelWidth &&
          gridColumns == other.gridColumns &&
          handScale == other.handScale &&
          fieldHudInset == other.fieldHudInset &&
          statusScale == other.statusScale;

  @override
  int get hashCode => Object.hash(
    viewport,
    safePadding,
    safeRect,
    scale,
    slackX,
    slackY,
    pagePadding,
    dialogMaxSize,
    dockedPanelWidth,
    gridColumns,
    handScale,
    fieldHudInset,
    statusScale,
  );
}

class DuelRoomLayout extends InheritedWidget {
  const DuelRoomLayout({super.key, required this.spec, required super.child});

  final DuelRoomLayoutSpec spec;

  static DuelRoomLayoutSpec of(BuildContext context) =>
      maybeOf(context) ?? DuelRoomLayoutSpec.fixed;

  static DuelRoomLayoutSpec? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DuelRoomLayout>()?.spec;

  @override
  bool updateShouldNotify(DuelRoomLayout oldWidget) => oldWidget.spec != spec;
}

/// 从 Scaffold 实际分配的区域取尺寸。键盘压缩 body 后无需再次扣除键盘高度。
class DuelRoomViewport extends StatelessWidget {
  const DuelRoomViewport({super.key, required this.child});
  final Widget child;

  /// 上游已经处理安全边距；布局入口不重复扣除，保持全屏坐标。
  static EdgeInsets safeInsets(MediaQueryData media) => EdgeInsets.zero;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final media = MediaQuery.of(context);
      final size = Size(
        box.hasBoundedWidth ? box.maxWidth : media.size.width,
        box.hasBoundedHeight ? box.maxHeight : media.size.height,
      );
      return DuelRoomLayout(
        spec: DuelRoomLayoutSpec.resolve(size, safeInsets(media)),
        child: child,
      );
    },
  );
}
