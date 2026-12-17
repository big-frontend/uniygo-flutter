import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/material.dart';

import 'card_component.dart';
import 'card_paint.dart';

/// 2D 卡背/牌堆背/外发光层（[Component]）。
///
/// 与表侧卡面的 [CardImage] 分工：本组件只负责外发光以及里侧卡背 /
/// 卡组顶牌堆背的 Canvas 绘制，渲染顺序排在卡面图片之前。
class CardBack extends Component {
  CardBack({
    required this.owner,
    required this.width,
    required this.height,
    required this.radius,
    super.priority,
  });

  final CardComponent owner;
  final double width;
  final double height;
  final double radius;

  static final _imagePaint = Paint();
  static final _glowPaint = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
  static final _deckBackGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: const [Color(0xFF071018), Color(0xFF15314E), Color(0xFF050910)],
    stops: const [0.0, 0.52, 1.0],
  );
  static final _deckStripePaint = Paint()
    ..color = const Color(0x2800F0FF)
    ..strokeWidth = 2.0;
  static final _deckRingPaint = Paint()
    ..color = const Color(0x6600F0FF)
    ..style = PaintingStyle.stroke;
  static final _deckDiamondFillPaint = Paint()..color = const Color(0x2200F0FF);
  static final _deckDiamondStrokePaint = Paint()
    ..color = const Color(0xAA9AEFFF)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.2;
  static final _deckBorderPaint = Paint()
    ..color = const Color(0xAA9AEFFF)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.1;

  /// 绘制外发光；守备横置时与卡体一起旋转/缩放。
  @override
  void render(Canvas canvas) {
    if (width <= 0 || height <= 0) return;
    canvas.save();
    canvas.translate(width / 2, height / 2);
    if (owner.rotated) {
      canvas.rotate(math.pi / 2);
      canvas.scale(0.74, 0.74);
    }
    final rect = Rect.fromCenter(
      center: Offset.zero,
      width: width,
      height: height,
    );
    _paintGlow(canvas, rect);
    if (owner.bodyVisible && owner.faceDown) {
      final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));
      if (owner.deckTop) {
        paintDeckBack(canvas, rect, rrect);
      } else {
        paintCardBack(canvas, rect, rrect);
      }
    }
    canvas.restore();
  }

  void _paintGlow(Canvas canvas, Rect rect) {
    final color = owner.glowColor;
    if (color == null) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.inflate(4), const Radius.circular(8)),
      _glowPaint..color = color,
    );
  }

  /// 里侧卡背：与 Widget 侧共用同一画法（烘成 Sprite 后缩放）。
  void paintCardBack(Canvas canvas, Rect rect, RRect rrect) {
    final sprite = CardPaint.cardBackSprite();
    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawImageRect(sprite.image, sprite.src, rect, _imagePaint);
    canvas.restore();
  }

  /// 卡组顶卡背（卡组/额外卡组的「一叠」语义，与普通里侧卡区分）。
  void paintDeckBack(Canvas canvas, Rect rect, RRect rrect) {
    canvas.drawRRect(
      rrect,
      Paint()..shader = _deckBackGradient.createShader(rect),
    );
    canvas.save();
    canvas.clipRRect(rrect);
    final shortSide = rect.shortestSide;
    final step = shortSide * 0.1515;
    for (
      double x = rect.left - rect.height;
      x < rect.right + rect.height;
      x += step
    ) {
      canvas.drawLine(
        Offset(x, rect.bottom),
        Offset(x + rect.height, rect.top),
        _deckStripePaint,
      );
    }
    for (final factor in const [0.18, 0.30, 0.44]) {
      canvas.drawCircle(
        rect.center,
        shortSide * factor,
        _deckRingPaint..strokeWidth = factor == 0.44 ? 1.2 : 1.0,
      );
    }
    final half = shortSide * 0.2273;
    final center = rect.center;
    final diamond = Path()
      ..moveTo(center.dx, center.dy - half)
      ..lineTo(center.dx + half, center.dy)
      ..lineTo(center.dx, center.dy + half)
      ..lineTo(center.dx - half, center.dy)
      ..close();
    canvas.drawPath(diamond, _deckDiamondFillPaint);
    canvas.drawPath(diamond, _deckDiamondStrokePaint);
    canvas.restore();
    canvas.drawRRect(rrect, _deckBorderPaint);
  }

  /// CardImage 在异步卡图未命中且禁止加载时调用（飞行卡走卡背兜底）。
  static void paintFaceFallback(Canvas canvas, Rect rect, RRect rrect) {
    final sprite = CardPaint.cardBackSprite();
    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawImageRect(sprite.image, sprite.src, rect, _imagePaint);
    canvas.restore();
  }
}
