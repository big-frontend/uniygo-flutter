import 'dart:math' as math;

import 'package:biz/theme/duel_theme.dart';
import 'package:biz/widgets/card_detail_inspector.dart';
import 'package:biz/widgets/card_image.dart';
import 'package:flutter/material.dart';
import 'package:resource_data/card_info.dart';

import '../deck_theme.dart';
import '../widgets/banlist_badge.dart';

/// 卡图宽高比（与卡图原比例一致）。
const cardWallAspect = 59 / 86;

/// 卡墙左右留白与顶部悬浮控件的占位高度。
const cardWallSidePadding = 14.0;
const cardWallTopReserve = 96.0;

/// 卡墙两侧最大偏转角（弧度）。
const cardWallMaxYaw = 0.30;

/// 沉浸式铺满视口的排布：先按可用高度决定「目标可见行数」与卡图高度，
/// 再由卡图宽度反推列数，列数向下取整后网格会把卡图放大到整行铺满。
({int columns, double gap, double cellWidth}) cardWallMetrics(
  BoxConstraints bounds, {
  double sidePadding = cardWallSidePadding,
  double topReserve = cardWallTopReserve,
}) {
  final width = bounds.maxWidth - sidePadding * 2;
  final height = (bounds.maxHeight - topReserve).clamp(120.0, 100000.0);
  final gap = width < 600 ? 6.0 : 8.0;
  final rows = height >= 720
      ? 4
      : height >= 520
      ? 3
      : 2;
  final raw = (height - gap * (rows - 1)) / rows;
  // 卡图上下限：上限避免超宽屏把卡图放到失真，下限保证矮窗口下卡图仍看得清。
  final cardHeight = raw.clamp(104.0, 260.0);
  final cardWidth = cardHeight * cardWallAspect;
  final columns = math.max(2, ((width + gap) / (cardWidth + gap)).floor());
  final cellWidth = (width - gap * (columns - 1)) / columns;
  return (columns: columns, gap: gap, cellWidth: cellWidth);
}

/// 卡片格子上最外层的 3D 变换矩阵（悬停前按所在列沿弧形墙偏转）。
Matrix4 cardWallTileMatrix({
  required double yaw,
  Offset pointer = Offset.zero,
  bool hovered = false,
}) {
  final m = Matrix4.identity()
    ..setEntry(3, 2, 0.0012)
    ..rotateY(yaw);
  if (hovered) {
    // 悬停：跟随指针做小幅俯仰与偏转，并往前抬起放大。
    m
      ..rotateX(-pointer.dy * 0.16)
      ..rotateY(pointer.dx * 0.20)
      ..scaleByDouble(1.07, 1.07, 1.07, 1);
  }
  return m;
}

/// 卡池/卡包格子：3D 透视卡图（沿弧形墙偏转 + 悬停跟随指针倾斜放大）。
class CardWallTile extends StatefulWidget {
  const CardWallTile({
    super.key,
    required this.info,
    required this.onTap,
    required this.yaw,
    this.keyPrefix = 'card-pool',
    this.status,
  });

  final CardInfo info;
  final VoidCallback onTap;

  /// 卡墙偏转角（弧度）：离屏心越远越大。
  final double yaw;

  /// 测试键前缀：格子 `$keyPrefix-card-<code>`，点击区 `$keyPrefix-tap-<code>`。
  final String keyPrefix;

  /// 当前环境禁限状态（禁止/限制/准限制），为空不显示角标。
  final String? status;

  @override
  State<CardWallTile> createState() => _CardWallTileState();
}

class _CardWallTileState extends State<CardWallTile> {
  /// 指针在卡面上的归一化位置（各轴 -1..1）。
  Offset _pointer = Offset.zero;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) => MouseRegion(
      onEnter: (_) {
        if (_hovered) return;
        setState(() => _hovered = true);
      },
      onHover: (event) {
        final w = bounds.maxWidth;
        final h = bounds.maxHeight;
        if (w <= 0 || h <= 0) return;
        final dx = ((event.localPosition.dx / w) * 2 - 1).clamp(-1.0, 1.0);
        final dy = ((event.localPosition.dy / h) * 2 - 1).clamp(-1.0, 1.0);
        if ((dx - _pointer.dx).abs() < 0.02 &&
            (dy - _pointer.dy).abs() < 0.02) {
          return;
        }
        setState(() => _pointer = Offset(dx, dy));
      },
      onExit: (_) {
        if (!_hovered && _pointer == Offset.zero) return;
        setState(() {
          _hovered = false;
          _pointer = Offset.zero;
        });
      },
      child: Transform(
        alignment: Alignment.center,
        transform: cardWallTileMatrix(
          yaw: widget.yaw,
          pointer: _pointer,
          hovered: _hovered,
        ),
        child: _card(),
      ),
    ),
  );

  Widget _card() => Stack(
    fit: StackFit.expand,
    children: [
      Transform.scale(
        scale: _hovered ? 1.0 : 0.965,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(7),
          child: CardImage(code: widget.info.code, width: 96, height: 140),
        ),
      ),
      Positioned.fill(
        child: Material(
          color: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(7),
            side: BorderSide(
              color: _hovered
                  ? DuelColors.accent.withValues(alpha: .7)
                  : Colors.white10,
            ),
          ),
          child: Semantics(
            label: widget.info.name,
            button: true,
            child: InkWell(
              key: ValueKey('${widget.keyPrefix}-tap-${widget.info.code}'),
              onTap: widget.onTap,
              borderRadius: BorderRadius.circular(7),
              hoverColor: DuelColors.accent.withValues(alpha: .10),
            ),
          ),
        ),
      ),
      if (widget.status != null)
        Positioned(
          top: 2,
          left: 2,
          child: BanlistCornerBadge(status: widget.status!),
        ),
    ],
  );
}

const _inspectorStyle = CardDetailInspectorStyle(
  accent: DeckCenterTheme.cyan,
  gold: DeckCenterTheme.gold,
  textPrimary: DeckCenterTheme.text,
  textSecondary: DuelColors.textSecondary,
  attackColor: DeckCenterTheme.gold,
  danger: DeckCenterTheme.danger,
  panel: DeckCenterTheme.panel,
  panelBorder: Colors.transparent,
  radius: 10,
  glow: false,
  headerPadding: EdgeInsets.fromLTRB(11, 9, 8, 9),
  bodyPadding: EdgeInsets.fromLTRB(12, 8, 12, 10),
  sectionGap: 9,
  chipGap: 3,
  headerFontSize: 14,
  nameFontSize: 16,
  bodyFontSize: 13,
  chipFontSize: 11,
  statFontSize: 13,
);

/// 点卡片：全屏浮层展示放大的 3D 卡图与详情。
void showCardInspectDialog(BuildContext context, CardInfo info) {
  FocusScope.of(context).unfocus();
  showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '卡片详情',
    barrierColor: const Color(0xD903060C),
    transitionDuration: const Duration(milliseconds: 160),
    pageBuilder: (dialogContext, _, _) {
      final media = MediaQuery.sizeOf(dialogContext);
      // 宽屏并排展示放大的 3D 卡图 + 详情；窄屏空间不足，只留详情（内部可滚动）。
      final wide = media.width >= 900 && media.height >= 520;
      final inspector = SizedBox(
        width: wide ? 330 : math.min(400, media.width - 48),
        height: math.min(wide ? 520 : 560, media.height - 48),
        child: CardDetailInspector(
          code: info.code,
          info: info,
          onClose: () => Navigator.of(dialogContext).pop(),
          style: _inspectorStyle,
        ),
      );
      return Center(
        child: wide
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _CardFloat3D(
                    code: info.code,
                    height: math.min(560, media.height * 0.7),
                  ),
                  const SizedBox(width: 24),
                  inspector,
                ],
              )
            : inspector,
      );
    },
  );
}

/// 详情浮层里单独放大的 3D 卡图。
class _CardFloat3D extends StatelessWidget {
  const _CardFloat3D({required this.code, required this.height});

  final int code;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    width: height * (59 / 86),
    child: Transform(
      alignment: Alignment.center,
      transform: Matrix4.identity()
        ..setEntry(3, 2, 0.0009)
        ..rotateY(-0.16)
        ..rotateX(0.05),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF00F0FF).withValues(alpha: .22),
              blurRadius: 26,
              spreadRadius: 2,
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: CardImage(code: code, width: 200, height: 292),
        ),
      ),
    ),
  );
}
