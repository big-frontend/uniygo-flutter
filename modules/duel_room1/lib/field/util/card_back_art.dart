import 'package:flutter/painting.dart';
import '../../theme/celestial_art.dart';
import 'package:duel_room1/theme/duel_theme.dart';

/// 卡背的统一画法（纯 Canvas，Flame 组件与 Flutter Widget 共用）。
///
/// 场上的里侧卡、手牌、飞牌、卡组洗切、区域浏览/表示形式弹窗里的
/// 里侧卡都从这一处取卡背，避免每个容器各画一套（深蓝渐变 + 斜纹 +
/// 双层金框 + 中心圆环菱形）。
///
/// 这里是**几何与配色**的唯一来源；渲染方式由调用方决定：
/// - Flame 侧经 [CardPaint.cardBackSprite] 烘成一次 Sprite 复用；
/// - Widget 侧经 [CustomPaint] 直接绘制（见 CardWidget 的 CardBackface）。
abstract final class CardBackArt {
  /// 卡背底色：深蓝黑渐变。
  static const _backGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF13374A), Color(0xFF060D20)],
  );

  static final Paint _stripePaint = Paint()
    ..color = const Color(0xFF465378).withValues(alpha: 0.35)
    ..strokeWidth = 0.6
    ..style = PaintingStyle.stroke;

  static final Paint _innerBorderPaint = Paint()
    ..color = DuelTheme.gold.withValues(alpha: 0.75)
    ..strokeWidth = 1.0
    ..style = PaintingStyle.stroke;

  static final Paint _innerThinPaint = Paint()
    ..color = DuelTheme.gold.withValues(alpha: 0.30)
    ..strokeWidth = 0.5
    ..style = PaintingStyle.stroke;

  static final Paint _ringPaint = Paint()
    ..color = DuelTheme.gold
    ..strokeWidth = 1.4
    ..style = PaintingStyle.stroke;

  static final Paint _ringGlowPaint = Paint()
    ..color = DuelTheme.accent.withValues(alpha: 0.55)
    ..strokeWidth = 0.8
    ..style = PaintingStyle.stroke;

  static final Paint _diamondPaint = Paint()
    ..color = DuelTheme.accent.withValues(alpha: 0.85);

  /// 在 [rrect] 内绘制卡背；角部已按 [rrect] 的圆角裁切。
  static void paint(Canvas canvas, RRect rrect) {
    final rect = rrect.outerRect;
    if (rect.isEmpty) return;
    canvas.save();
    canvas.clipRRect(rrect);

    canvas.drawRect(rect, Paint()..shader = _backGradient.createShader(rect));

    // 细密斜纹：步长与卡背分辨率无关，按短边取比例保证缩放后仍均匀。
    final step = rect.shortestSide * 0.047;
    if (step > 0.5) {
      for (double x = rect.left - rect.height; x < rect.right; x += step) {
        canvas.drawLine(
          Offset(x, rect.top),
          Offset(x + rect.height, rect.bottom),
          _stripePaint,
        );
      }
    }

    canvas.restore();

    // 双层金线内框。
    final inner = rect.deflate(rect.shortestSide * 0.031);
    canvas.drawRRect(
      RRect.fromRectAndRadius(inner, const Radius.circular(3)),
      _innerBorderPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(inner.deflate(2.0), const Radius.circular(2)),
      _innerThinPaint,
    );

    // 中心徽记：金环 + 青色细环 + 旋转 45° 菱形。
    final center = rect.center;
    final radius = rect.shortestSide * 0.28;
    CelestialArt.dial(
      canvas,
      center,
      radius * 1.36,
      DuelTheme.gold.withAlpha(130),
    );
    canvas.drawCircle(center, radius, _ringPaint);
    canvas.drawCircle(center, radius - 2.0, _ringGlowPaint);

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(0.785398); // π/4
    final half = radius * 0.45;
    canvas.drawRect(
      Rect.fromCenter(center: Offset.zero, width: half * 2, height: half * 2),
      _diamondPaint,
    );
    canvas.restore();
    CelestialArt.star(
      canvas,
      center,
      radius * .91,
      Paint()..color = DuelTheme.ivory,
    );
    for (final sign in [-1.0, 1.0]) {
      CelestialArt.star(
        canvas,
        center + Offset(0, sign * rect.height * .36),
        radius * .27,
        Paint()..color = DuelTheme.gold,
      );
    }
  }
}
