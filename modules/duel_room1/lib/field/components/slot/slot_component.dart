import 'package:flame/components.dart';
import 'package:flame/text.dart';
import 'package:flutter/material.dart';

import 'package:duel_room1/field/components/card/card_component.dart';

import 'slot_hover_effect.dart';
import 'package:duel_room1/field/components/zone/zone_slot_spec.dart';
import 'package:duel_room1/field/util/duel_field_layout.dart';
import 'package:duel_room1/theme/duel_theme.dart';

/// 场地卡槽：**格子**本身（边框/发光/hover 缩放/高亮/空位标签/空槽数量）。
///
/// 卡体 [CardComponent] 由 [ZoneGridComponent] 创建、更新与回收，
/// 通过 [attachCard] 挂到卡槽上——卡槽只负责摆位、渲染层级与 hover
/// 缩放，不接收指针事件，也不再持有快照状态。
class SlotComponent extends PositionComponent {
  /// 卡体尺寸（比槽位小 2px、圆角 5）。
  static const double cardWidth = DuelFieldLayout.slotWidth - 2;
  static const double cardHeight = DuelFieldLayout.slotHeight - 2;

  // TextPaint 内部按文本缓存 TextPainter，避免每帧重新 layout。
  static final _labelPaint = TextPaint(
    style: TextStyle(
      color: DuelTheme.textBody.withValues(alpha: 0.57),
      fontSize: 10,
      fontWeight: FontWeight.w800,
      fontFamily: 'Orbitron',
    ),
  );

  // ── 渲染缓存 ──
  // 槽位几何全部来自 DuelFieldLayout 常量：RRect 一次性构建复用，
  // 避免每帧分配。动态 alpha / 颜色留在热路径：复用实例 Paint，每帧只改
  // color/strokeWidth。
  static final _slotRRect = RRect.fromRectAndRadius(
    Rect.fromCenter(
      center: Offset.zero,
      width: DuelFieldLayout.slotWidth,
      height: DuelFieldLayout.slotHeight,
    ),
    const Radius.circular(6),
  );
  static final _hoverGlowRRect = RRect.fromRectAndRadius(
    Rect.fromCenter(
      center: Offset.zero,
      width: DuelFieldLayout.slotWidth + 16,
      height: DuelFieldLayout.slotHeight + 16,
    ),
    const Radius.circular(10),
  );
  // 实例级复用 Paint：颜色/线宽随 hover、accent(isEMZ)、高亮态动态设置。
  static final _corners = _cornerMarks();

  static Path _cornerMarks() {
    final path = Path();
    for (final x in [-1.0, 1.0]) {
      for (final y in [-1.0, 1.0]) {
        final dx = x * (DuelFieldLayout.slotWidth / 2 - 3),
            dy = y * (DuelFieldLayout.slotHeight / 2 - 3);
        path
          ..moveTo(dx - x * 8, dy)
          ..lineTo(dx - x * 2, dy)
          ..lineTo(dx, dy - y * 2)
          ..lineTo(dx, dy - y * 8);
      }
    }
    return path;
  }

  final Paint _slotFillPaint = Paint();
  final Paint _slotStrokePaint = Paint()..style = PaintingStyle.stroke;
  final Paint _hoverGlowPaint = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 20);

  final String label;
  final bool isEMZ;

  /// 选择/放置高亮态（由 [ZoneGridComponent] 决定后写入）。
  CardSlotHighlight highlight;

  /// 点槽位（放置目标 / 检视 / 选卡），由 [ZoneGridComponent] 注入。
  VoidCallback? onTap;

  /// 挂在本槽位上的卡体；生命周期由 [ZoneGridComponent] 持有。
  CardComponent? _card;

  bool _hovered = false;
  final SlotHoverEffect _hoverEffect = SlotHoverEffect();

  SlotComponent({
    required this.label,
    this.isEMZ = false,
    this.highlight = CardSlotHighlight.none,
  }) : super(
         // 命中热区比视觉槽位大（仅影响 hit test；渲染以槽位常量为中心
         // 对称绘制，不受组件 size 影响），见 DuelFieldLayout 注释。
         size: Vector2(
           DuelFieldLayout.slotHitWidth,
           DuelFieldLayout.slotHitHeight,
         ),
         anchor: Anchor.center,
       );

  /// 当前挂载的卡体（测试 / 上下文菜单查询用）。
  CardComponent? get cardComponent => _card;

  /// 高亮层：旧实现里高亮画在卡面之上，卡体拆成子组件后需要单独一层
  /// 才能保持同样的层叠（选择/放置态的填充要罩住卡片本体）。
  late final _SlotHighlightOverlay _highlightOverlay = _SlotHighlightOverlay();

  /// 空槽位文字使用 Flame 内置 [TextComponent]（卡槽中心绘制）。
  late final TextComponent<TextPaint> _labelText = TextComponent<TextPaint>(
    text: label,
    textRenderer: _labelPaint,
    anchor: Anchor.center,
    position: Vector2(size.x / 2, size.y / 2),
  );

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    addAll([_labelText, _highlightOverlay]);
  }

  /// 挂载卡体（由 [ZoneGridComponent] 在构建/回收时调用）。
  void attachCard(CardComponent card) {
    _card = card;
    card.position = Vector2(
      (size.x - cardWidth) / 2,
      (size.y - cardHeight) / 2,
    );
    add(card);
  }

  /// 原地更新槽位 chrome（不销毁重建）。
  void updateChrome({
    required CardSlotHighlight highlight,
    required VoidCallback? onTap,
    required bool hasCard,
  }) {
    this.highlight = highlight;
    this.onTap = onTap;
    final text = hasCard ? '' : label;
    if (_labelText.text != text) _labelText.text = text;
    _highlightOverlay.updateState(highlight: highlight, hasCard: hasCard);
  }

  @override
  void render(Canvas canvas) {
    // 1. 组件 position 由 [ZoneGridComponent] 设置；把原点移到命中区中心，
    //    再绘制视觉槽位。
    canvas.save();
    canvas.translate(size.x / 2, size.y / 2);

    final Color accentColor = isEMZ || position.y == 0
        ? DuelTheme.gold
        : position.y < 0
        ? DuelTheme.rose
        : DuelTheme.aqua;

    // 2. 绘制发光底座
    if (_hovered) {
      canvas.drawRRect(
        _hoverGlowRRect,
        _hoverGlowPaint..color = accentColor.withValues(alpha: 0.4),
      );
    }

    // 3. Make the frame legible across the engraved surface.
    canvas.drawRRect(
      _slotRRect,
      _slotFillPaint
        ..color = _hovered
            ? accentColor.withAlpha(48)
            : DuelTheme.background.withAlpha(154),
    );
    canvas.drawRRect(
      _slotRRect,
      _slotStrokePaint
        ..color = _hovered ? accentColor : accentColor.withValues(alpha: 0.35)
        ..strokeWidth = _hovered ? 2.0 : 1.0,
    );
    canvas.drawPath(
      _corners,
      _slotStrokePaint
        ..color = accentColor.withAlpha(_hovered ? 255 : 157)
        ..strokeWidth = 1.25,
    );

    canvas.restore();
  }

  /// hover 由卡体的 onHoverChanged 驱动（卡槽自己不再接收指针事件）。
  void setHovered(bool value) {
    if (value == _hovered) return;
    _hovered = value;
    _hoverEffect.apply(this, value);
  }
}

/// 槽位高亮层：层叠在卡体之上，自绘选择/放置高亮。
///
/// 用独立子组件而不是在卡槽 render 里画：Flame 父组件永远先于子组件
/// 渲染，高亮必须罩在卡体之上才能保持旧层叠顺序。
class _SlotHighlightOverlay extends PositionComponent {
  _SlotHighlightOverlay() : super(priority: 1);

  CardSlotHighlight highlight = CardSlotHighlight.none;
  bool hasCard = false;

  static final _slotRRect = RRect.fromRectAndRadius(
    Rect.fromCenter(
      center: Offset.zero,
      width: DuelFieldLayout.slotWidth,
      height: DuelFieldLayout.slotHeight,
    ),
    const Radius.circular(6),
  );
  static final _highlightGlowRRect = RRect.fromRectAndRadius(
    _slotRRect.outerRect.inflate(8),
    const Radius.circular(12),
  );
  static final _highlightRRect = _slotRRect.inflate(3);

  final Paint _highlightGlowPaint = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
  final Paint _highlightFillPaint = Paint();
  final Paint _highlightStrokePaint = Paint()..style = PaintingStyle.stroke;

  void updateState({
    required CardSlotHighlight highlight,
    required bool hasCard,
  }) {
    this.highlight = highlight;
    this.hasCard = hasCard;
  }

  @override
  void render(Canvas canvas) {
    canvas.save();
    canvas.translate(
      DuelFieldLayout.slotHitWidth / 2,
      DuelFieldLayout.slotHitHeight / 2,
    );
    if (highlight != CardSlotHighlight.none) _renderHighlight(canvas);
    canvas.restore();
  }

  void _renderHighlight(Canvas canvas) {
    final isChecked = highlight == CardSlotHighlight.checked;
    final color = isChecked ? DuelTheme.gold : DuelTheme.aqua;
    canvas.drawRRect(
      _highlightGlowRRect,
      _highlightGlowPaint..color = color.withValues(alpha: 0.45),
    );
    canvas.drawRRect(
      _highlightRRect,
      _highlightFillPaint
        ..color = color.withValues(alpha: isChecked ? 0.22 : 0.12),
    );
    canvas.drawRRect(
      _highlightRRect,
      _highlightStrokePaint
        ..color = color
        ..strokeWidth = isChecked ? 2.5 : 2.0,
    );
  }
}
