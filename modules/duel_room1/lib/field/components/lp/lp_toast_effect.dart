import 'dart:math';
import 'dart:ui';

import 'package:biz/duel/states/duel_lp_state.dart';
import 'package:flame/components.dart';
import 'package:flame/text.dart';
import 'package:duel_room1/theme/duel_theme.dart';

import 'lp_toast_feed.dart';

/// LP toast 自身动画绘制：150ms easeOutBack 弹入 + 停留 + 末 350ms 上飘淡出。
class LpToastEffect {
  static const double totalMs = 1400.0;
  static const double scaleInMs = 150.0;
  static const double fadeOutMs = 350.0;

  void paint(
    Canvas canvas, {
    required LpToastEntry entry,
    required double elapsedMs,
    required Vector2 size,
    required double zoom,
  }) {
    // 弹入缩放（easeOutBack）。
    final scaleT = (elapsedMs / scaleInMs).clamp(0.0, 1.0);
    final scale = _easeOutBack(scaleT);
    // 末段上飘 + 淡出。
    final fadeT = ((elapsedMs - (totalMs - fadeOutMs)) / fadeOutMs).clamp(
      0.0,
      1.0,
    );
    final opacity = 1.0 - fadeT;
    final rise = fadeT * 18;

    final color = switch (entry.kind) {
      LpChangeKind.damage => const Color(0xFFFF5252),
      LpChangeKind.recover => const Color(0xFF69F0AE),
      LpChangeKind.pay => const Color(0xFFFFD740),
      LpChangeKind.set => const Color(0xFF90A4AE),
    };
    final label = switch (entry.kind) {
      LpChangeKind.damage => '伤害',
      LpChangeKind.recover => '回复',
      LpChangeKind.pay => '支付',
      LpChangeKind.set => '变动',
    };
    final deltaText = entry.delta > 0 ? '+${entry.delta}' : '${entry.delta}';

    canvas.save();
    canvas.translate(size.x / 2, size.y / 2 - rise * zoom);
    canvas.scale(scale * zoom);

    final rect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: size.x, height: size.y),
      const Radius.circular(10),
    );
    canvas.drawRRect(
      rect,
      Paint()..color = DuelTheme.panelGlass.withValues(alpha: 0.9 * opacity),
    );
    canvas.drawRRect(
      rect,
      Paint()
        ..color = color.withValues(alpha: 0.7 * opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    TextPaint(
      style: TextStyle(
        color: color.withValues(alpha: opacity),
        fontSize: 18,
        fontWeight: FontWeight.w900,
        fontFamily: 'Orbitron',
      ),
    ).render(canvas, deltaText, Vector2(0, -7), anchor: Anchor.center);
    TextPaint(
      style: TextStyle(
        color: const Color(0xFFFFFFFF).withValues(alpha: 0.85 * opacity),
        fontSize: 9,
        fontWeight: FontWeight.w700,
      ),
    ).render(canvas, label, Vector2(0, 12), anchor: Anchor.center);

    canvas.restore();
  }

  double _easeOutBack(double x) {
    const c1 = 1.70158;
    const c3 = c1 + 1;
    return 1 + c3 * pow(x - 1, 3) + c1 * pow(x - 1, 2);
  }
}
