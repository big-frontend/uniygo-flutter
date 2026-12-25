import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flame/extensions.dart' show CanvasExtension;
import 'package:flame/game.dart' show Transform2D;
import 'package:flutter/material.dart' hide Matrix4;
import 'package:biz/duel/states/duel_chain_state.dart';
import 'package:duel_room1/theme/duel_theme.dart';

import 'card_component.dart';

/// 2D 卡面前景图组件（[Component]）。
///
/// 负责整卡范围的前景视觉层，渲染顺序排在卡面与 [CardBadge] 角标之后：
/// - 外发光层（卡体激活/选中的底层光晕）；
/// - 卡面发光/描边/置灰状态层（选中、可选中、自定义描边、置灰）；
/// - 前景图（当前为连锁失败 BAN 覆盖层：压暗 + 危险色外框 + 斜纹封条 +
///   贯穿斜杠 + 中心禁止符号与文案）；后续其他种类直接在这里扩展绘制。
class CardForeground extends Component {
  CardForeground({
    required this.owner,
    required this.width,
    required this.height,
    required this.radius,
  }) : super(priority: 3);

  final CardComponent owner;
  final double width;
  final double height;
  final double radius;

  static final _banNegatedTextPaint = TextPaint(
    style: const TextStyle(
      color: Color(0xFFFFF1F3),
      fontSize: 10,
      fontWeight: FontWeight.w900,
      height: 1,
    ),
  );
  static final _banDisabledTextPaint = TextPaint(
    style: const TextStyle(
      color: Color(0xFFFFF6E6),
      fontSize: 10,
      fontWeight: FontWeight.w900,
      height: 1,
    ),
  );

  static final _glowPaint = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
  static final _dimPaint = Paint()
    ..color = Colors.black.withValues(alpha: 0.55);
  static const _selectRingColor = DuelTheme.accent;

  @override
  void render(Canvas canvas) {
    if (width <= 0 || height <= 0) return;
    if (!owner.glowRenderedByParent) renderOuterGlow(canvas);
    _paintState(canvas);
    final failure = owner.chainFailure;
    if (failure == null) return;
    _paintChainBanOverlay(canvas, failure);
  }

  /// 外发光层：只画在卡体轮廓之外，避免前景层绘制时盖染卡面。
  /// 守备横置时与卡体一起旋转/缩放，保持原来的视觉位置。
  ///
  /// [worldTransform] 为卡体相对当前画布的全局变换（手牌栏父级在屏幕空间
  /// 统一绘制外发光时传入卡体的 `transform`）；为 null 时按组件自身局部绘制
  /// （普通场卡：前景层挂在卡体下，画布已带卡体变换）。
  void renderOuterGlow(Canvas canvas, {Transform2D? worldTransform}) {
    final color = owner.glowColor;
    if (color == null) return;
    // 发光以卡体中心为原点，单位与卡体局部尺寸一致。
    final cardRect = Rect.fromCenter(
      center: Offset.zero,
      width: width,
      height: height,
    );
    final cardPath = Path()
      ..addRRect(RRect.fromRectAndRadius(cardRect, Radius.circular(radius)));
    final outerBounds = Path()..addRect(cardRect.inflate(48));
    final outside = Path.combine(
      PathOperation.difference,
      outerBounds,
      cardPath,
    );
    final glow = _glowPaint..color = color;
    canvas.save();
    if (worldTransform != null) {
      // 卡体世界变换：position（卡心）/ 旋转（扇形角）/ 缩放（选中放大）。
      canvas.transform2D(worldTransform);
      canvas.translate(width / 2, height / 2);
    } else {
      canvas.translate(width / 2, height / 2);
      if (owner.rotated) {
        canvas.rotate(math.pi / 2);
        canvas.scale(0.74, 0.74);
      }
    }
    // 柔光模糊半径已在画布坐标系下随世界矩阵缩放，随卡体尺寸一起放大。
    canvas.clipPath(outside);
    canvas.drawRRect(
      RRect.fromRectAndRadius(cardRect.inflate(4), const Radius.circular(8)),
      glow,
    );
    canvas.restore();
  }

  /// 卡面发光/描边/置灰状态层：选中、可选中、自定义边框与置灰覆盖。
  void _paintState(Canvas canvas) {
    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, width, height),
      Radius.circular(radius),
    );
    final color = owner.borderColor;
    if (color != null) {
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = owner.borderWidth,
      );
    } else if (owner.isSelected || owner.isSelectable) {
      final ring = _selectRingColor.withValues(
        alpha: owner.isSelected ? 1.0 : 0.55,
      );
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = ring
          ..style = PaintingStyle.stroke
          ..strokeWidth = owner.isSelected ? 2.0 : 1.5,
      );
    }
    if (owner.dimmed) {
      canvas.drawRRect(rrect, _dimPaint);
    }
  }

  /// 连锁失败 BAN 覆盖层：压暗卡面 + 危险色外框 + 斜纹封条 + 贯穿斜杠 +
  /// 中心禁止符号与文案（红「发动无效」/ 琥珀「效果无效」）。
  void _paintChainBanOverlay(Canvas canvas, ChainFailure failure) {
    final accent = failure == ChainFailure.negated
        ? const Color(0xFFFF3B5C)
        : DuelTheme.warning;
    final label = failure == ChainFailure.negated ? '发动无效' : '效果无效';
    // 绘制坐标与 CardBadge 同一套：卡面左上角为原点，范围 (0,0)..(width,height)。
    final rect = Rect.fromLTWH(0, 0, width, height);
    final center = Offset(width / 2, height / 2);
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    canvas.save();
    canvas.clipRRect(rrect);
    // 压暗卡面（保留卡图可辨认）。
    canvas.drawRect(rect, Paint()..color = const Color(0x99050A12));
    // 斜纹封条质感。
    final stripe = Paint()
      ..color = accent.withValues(alpha: 0.14)
      ..strokeWidth = 5;
    for (var x = -height; x < width + height; x += 12) {
      canvas.drawLine(Offset(x, height), Offset(x + height, 0), stripe);
    }
    // 贯穿斜杠（禁用标志）：左下 → 右上。
    canvas.drawLine(
      Offset(4, height - 6),
      Offset(width - 4, 6),
      Paint()
        ..color = accent.withValues(alpha: 0.85)
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
    // 危险色外框。
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(1), Radius.circular(radius)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = accent,
    );
    // 中心封条带。
    final bandH = (height * 0.24).clamp(14.0, 22.0).toDouble();
    final band = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: width - 6, height: bandH),
      const Radius.circular(5),
    );
    canvas.drawRRect(band, Paint()..color = const Color(0xE60A0E18));
    canvas.drawRRect(
      band,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = accent,
    );
    // 禁止符号（圆圈 + 斜杠）。
    final icon = Offset(15, center.dy);
    canvas.drawCircle(
      icon,
      5.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..color = accent,
    );
    canvas.drawLine(
      icon + const Offset(-3.8, -3.8),
      icon + const Offset(3.8, 3.8),
      Paint()
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round
        ..color = accent,
    );
    // 文案。
    (failure == ChainFailure.negated
            ? _banNegatedTextPaint
            : _banDisabledTextPaint)
        .render(
          canvas,
          label,
          Vector2(center.dx + 8, center.dy),
          anchor: Anchor.center,
        );
  }
}
