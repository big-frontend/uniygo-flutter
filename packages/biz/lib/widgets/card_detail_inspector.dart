import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:resource_data/card_info.dart';

import 'card_image.dart';

/// 卡牌详情检视组件的可替换视觉 token。
///
/// 组件下沉到 biz 后不依赖各模块主题；决斗房间（HudTheme）与卡组中心
/// （DeckCenterTheme）在调用处把各自 token 映射进来，默认值取两者共用的
/// 深色赛博色板。
class CardDetailInspectorStyle {
  const CardDetailInspectorStyle({
    this.accent = const Color(0xFF37E2FF),
    this.gold = const Color(0xFFFFD75A),
    this.textPrimary = const Color(0xFFEAF2FF),
    this.textSecondary = const Color(0xFF8A93A8),
    this.attackColor = const Color(0xFFFF5A94),
    this.danger = const Color(0xFFFF667A),
    this.panel = const Color(0xFF09131F),
    this.panelBorder = const Color(0xFF183047),
    this.radius = 14,
    this.glow = true,
    this.headerPadding = const EdgeInsets.fromLTRB(16, 2, 6, 2),
    this.bodyPadding = const EdgeInsets.fromLTRB(14, 14, 14, 14),
    this.sectionGap = 12,
    this.chipGap = 6,
    this.headerFontSize = 13,
    this.nameFontSize = 16,
    this.bodyFontSize = 12,
    this.chipFontSize = 10,
    this.statFontSize = 13,
  });

  final Color accent;
  final Color gold;
  final Color textPrimary;
  final Color textSecondary;
  final Color attackColor;
  final Color danger;
  final Color panel;
  final Color panelBorder;
  final double radius;
  final bool glow;
  final EdgeInsets headerPadding;
  final EdgeInsets bodyPadding;
  final double sectionGap;
  final double chipGap;
  final double headerFontSize;
  final double nameFontSize;
  final double bodyFontSize;
  final double chipFontSize;
  final double statFontSize;

  /// 按局部系数等比放大/缩小排版尺寸（卡图更大时标题/正文同步放大）。
  CardDetailInspectorStyle scaled(double scale) {
    final s = scale.isFinite && scale > 0 ? scale : 1.0;
    if (s == 1.0) return this;
    return CardDetailInspectorStyle(
      accent: accent,
      gold: gold,
      textPrimary: textPrimary,
      textSecondary: textSecondary,
      attackColor: attackColor,
      danger: danger,
      panel: panel,
      panelBorder: panelBorder,
      radius: radius * s,
      glow: glow,
      headerPadding: EdgeInsets.fromLTRB(
        headerPadding.left * s,
        headerPadding.top * s,
        headerPadding.right * s,
        headerPadding.bottom * s,
      ),
      bodyPadding: EdgeInsets.fromLTRB(
        bodyPadding.left * s,
        bodyPadding.top * s,
        bodyPadding.right * s,
        bodyPadding.bottom * s,
      ),
      sectionGap: sectionGap * s,
      chipGap: chipGap * s,
      headerFontSize: headerFontSize * s,
      nameFontSize: nameFontSize * s,
      bodyFontSize: bodyFontSize * s,
      chipFontSize: chipFontSize * s,
      statFontSize: statFontSize * s,
    );
  }
}

/// 统一卡牌详情检视组件（2D / 3D 决斗房间与卡组中心共用）。
///
/// - 父级需提供有界高度：决斗房间用贴边抽屉的 Positioned(top/bottom)，
///   卡组中心用 Dialog/Expanded 限定高度；标题栏固定，内容整体滚动。
/// - 不显示卡密（#code 仅作为无 [info] 时的兜底标题）。
/// - 包含：卡图、卡名、类型/属性/种族/等级·阶级·连接/灵摆刻度/连接标记、
///   攻守、效果文本；可选 [banlistStatus] 禁限状态与 [onClose] 关闭按钮。
class CardDetailInspector extends StatelessWidget {
  const CardDetailInspector({
    super.key,
    this.code,
    this.info,
    this.onClose,
    this.banlistStatus,
    this.style = const CardDetailInspectorStyle(),
    this.width,
    this.maxCardWidth = 168,
    this.showHeader = true,
    this.closeExtent = 44,
    this.showCardImage = true,
  });

  /// 卡密兜底（[info] 为空时用于取卡图与标题）。
  final int? code;

  /// 卡牌详情；为空时仅展示卡图与卡密占位标题。
  final CardInfo? info;

  /// 关闭回调；为空时标题栏不显示关闭按钮。
  final VoidCallback? onClose;

  /// 禁限状态：禁止 / 限制 / 准限制。
  final String? banlistStatus;

  final CardDetailInspectorStyle style;

  /// 固定宽度；为空时撑满父级约束（宽高比由父级决定）。
  final double? width;

  /// 卡图最大宽度（按 59:86 实卡比例算高度）。
  final double maxCardWidth;

  final bool showHeader;
  final double closeExtent;

  /// 横屏外部已并排展示卡图时，只显示可滚动的文本信息。
  final bool showCardImage;

  @override
  Widget build(BuildContext context) {
    final resolvedCode = info?.code ?? code ?? 0;
    final card = info;
    final panel = Container(
      decoration: BoxDecoration(
        color: style.panel,
        borderRadius: BorderRadius.circular(style.radius),
        border: Border.all(color: style.panelBorder),
        boxShadow: style.glow
            ? [
                BoxShadow(
                  color: style.accent.withValues(alpha: 0.18),
                  blurRadius: 16,
                ),
                const BoxShadow(color: Color(0x66000000), blurRadius: 10),
              ]
            : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showHeader) _buildHeader(),
          Expanded(
            child: SingleChildScrollView(
              padding: style.bodyPadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    card?.name ??
                        (resolvedCode > 0 ? 'Card #$resolvedCode' : '未知卡片'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: style.textPrimary,
                      fontSize: style.nameFontSize,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.5,
                    ),
                  ),
                  if (showCardImage) ...[
                    SizedBox(height: style.sectionGap),
                    Center(child: _buildCardImage(resolvedCode)),
                  ],
                  if (card != null) ...[
                    SizedBox(height: style.sectionGap),
                    Wrap(
                      spacing: style.chipGap,
                      runSpacing: style.chipGap,
                      children: _chips(card),
                    ),
                    if (card.isMonster) ...[
                      SizedBox(height: style.sectionGap),
                      _buildStats(card),
                    ],
                    if (card.desc.isNotEmpty) ...[
                      SizedBox(height: style.sectionGap),
                      _buildDescription(card),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
    if (width == null) return panel;
    return SizedBox(width: width, child: panel);
  }

  Widget _buildHeader() => Container(
    padding: style.headerPadding,
    decoration: BoxDecoration(
      border: Border(
        bottom: BorderSide(color: style.accent.withValues(alpha: 0.14)),
      ),
    ),
    child: Row(
      children: [
        Text(
          '卡片详情',
          style: TextStyle(
            color: style.accent,
            fontSize: style.headerFontSize,
            fontWeight: FontWeight.w900,
            letterSpacing: 0.9,
          ),
        ),
        const Spacer(),
        if (onClose != null)
          Tooltip(
            message: '关闭',
            child: Semantics(
              label: '关闭',
              button: true,
              enabled: true,
              excludeSemantics: true,
              child: GestureDetector(
                key: const ValueKey('card-detail-close'),
                behavior: HitTestBehavior.opaque,
                onTap: onClose,
                child: SizedBox.square(
                  dimension: closeExtent,
                  child: Center(
                    child: Icon(
                      Icons.close,
                      color: style.accent,
                      size: math.min(18, closeExtent * .46),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _buildCardImage(int resolvedCode) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cardW = constraints.maxWidth.isFinite
            ? math.min(maxCardWidth, constraints.maxWidth)
            : maxCardWidth;
        final cardH = cardW * 86 / 59;
        return Container(
          key: const ValueKey('card-detail-image'),
          width: cardW,
          height: cardH,
          decoration: BoxDecoration(
            color: const Color(0xFF0D1624),
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: style.accent, width: 1.8),
            boxShadow: style.glow
                ? [
                    BoxShadow(
                      color: style.accent.withValues(alpha: 0.26),
                      blurRadius: 26,
                    ),
                  ]
                : null,
          ),
          clipBehavior: Clip.antiAlias,
          child: resolvedCode > 0
              ? CardImage(
                  code: resolvedCode,
                  width: cardW,
                  height: cardH,
                  fit: BoxFit.cover,
                )
              : Icon(
                  Icons.image_not_supported_outlined,
                  color: style.textSecondary,
                  size: math.min(cardW, cardH) * 0.35,
                ),
        );
      },
    );
  }

  List<Widget> _chips(CardInfo card) {
    final status = banlistStatus;
    final statusLabel = status == null ? null : _banlistLabel(status);
    return [
      if (statusLabel != null)
        _Chip(
          text: statusLabel,
          color: status == '禁止' ? style.danger : style.gold,
          style: style,
        ),
      if (card.typeText.isNotEmpty) _Chip(text: card.typeText, style: style),
      if (card.isMonster) ...[
        _Chip(text: card.attributeText, style: style),
        if (!card.isLink) _Chip(text: card.raceText, style: style),
        _Chip(text: _rankText(card), style: style),
      ],
      if (card.isPendulum)
        _Chip(text: '灵摆 ${card.lscale}/${card.rscale}', style: style),
      if (card.isLink)
        _Chip(text: '连接 ${_linkMarkerText(card.linkMarker)}', style: style),
    ];
  }

  Widget _buildStats(CardInfo card) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Text(
        _attackText(card),
        textAlign: TextAlign.center,
        style: TextStyle(
          color: style.accent,
          fontSize: style.statFontSize,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _buildDescription(CardInfo card) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Text(
        card.desc,
        style: TextStyle(
          color: style.textSecondary,
          fontSize: style.bodyFontSize,
          height: 1.5,
        ),
      ),
    );
  }

  static String _attackText(CardInfo card) {
    final atk = card.attack < 0 ? '?' : '${card.attack}';
    if (card.isLink) return 'ATK $atk';
    final def = card.defense < 0 ? '?' : '${card.defense}';
    return 'ATK $atk / DEF $def';
  }

  /// 等级：超量写 RANK（level 存负值，取绝对值）、连接写 LINK、灵摆写 LV，
  /// 其余写星——只写数字会看不懂。
  static String _rankText(CardInfo card) {
    final lv = card.level;
    if (card.isLink) return 'LINK $lv';
    if (card.isXyz) return 'RANK ${lv.abs()}';
    if (card.isPendulum) return 'LV $lv';
    return '★ $lv';
  }

  static String _linkMarkerText(int linkMarker) {
    if (linkMarker == 0) return '无';
    final markers = <String>[];
    if (linkMarker & 0x1 != 0) markers.add('下');
    if (linkMarker & 0x2 != 0) markers.add('左下');
    if (linkMarker & 0x4 != 0) markers.add('左');
    if (linkMarker & 0x8 != 0) markers.add('左上');
    if (linkMarker & 0x10 != 0) markers.add('上');
    if (linkMarker & 0x20 != 0) markers.add('右上');
    if (linkMarker & 0x40 != 0) markers.add('右');
    if (linkMarker & 0x80 != 0) markers.add('右下');
    return markers.join(' ');
  }

  static String? _banlistLabel(String status) {
    switch (status) {
      case '禁止':
        return '禁止';
      case '限制':
        return '限制 (最多1张)';
      case '准限制':
        return '准限制 (最多2张)';
      default:
        return null;
    }
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.text, required this.style, this.color});

  final String text;
  final CardDetailInspectorStyle style;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? style.gold;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: tint.withValues(alpha: 0.65)),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: tint,
          fontSize: style.chipFontSize,
          fontWeight: FontWeight.w700,
          height: 1.2,
        ),
      ),
    );
  }
}
