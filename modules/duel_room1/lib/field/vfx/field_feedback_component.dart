import 'dart:math' as math;

import 'package:duelink/duelink.dart' show CardDestroyKind;
import 'package:flame/components.dart';
import 'package:flutter/material.dart';
import 'package:duel_room1/theme/duel_theme.dart';

import '../duel_field_game.dart';
import 'card_destroy_feedback.dart';

/// 全屏/画面中心瞬时反馈层（viewport 屏幕空间）。
///
/// 负责 r1 原先缺失的几类「非卡片实体」反馈：场上交换的中心闪光、
/// Match Kill 全场红闪、Tag 换人的轻闪。动画只持有短生命周期脉冲，
/// 不依赖业务状态；由 [DuelFieldGame] 的回放层按 tick 触发。
class FieldFeedbackComponent extends PositionComponent
    with HasGameReference<DuelFieldGame> {
  FieldFeedbackComponent() : super(priority: 120);

  final List<_ScreenPulse> _pulses = [];

  void flash({
    required Color color,
    double duration = 0.35,
    double maxAlpha = 0.3,
    bool burst = false,
  }) {
    _pulses.add(
      _ScreenPulse(
        color: color,
        duration: duration,
        maxAlpha: maxAlpha,
        burst: burst,
      ),
    );
  }

  /// MSG_SWAP：场地中心短暂青白闪光 + 扩散环。
  void playFieldSwap() {
    flash(
      color: const Color(0xFFB7E7FF),
      duration: 0.34,
      maxAlpha: 0.20,
      burst: true,
    );
  }

  /// MSG_MATCH_KILL：全场红光闪一下，中心带强环。
  void playMatchKill() {
    flash(color: DuelTheme.danger, duration: 0.65, maxAlpha: 0.34, burst: true);
  }

  /// MSG_TAG_SWAP：换人时轻量青色闪，不遮挡换上的名牌。
  void playTagSwap() {
    flash(
      color: const Color(0xFF9FE8FF),
      duration: 0.32,
      maxAlpha: 0.14,
      burst: false,
    );
  }

  /// MSG_MOVE（破坏）：按破坏类型给出不同颜色与强度的全屏闪光；
  /// 由回放层在卡片实际离场（播放移动）的同一刻触发一次。
  void playCardDestroyed(CardDestroyKind kind) {
    final feedback = cardDestroyFeedbackOf(kind);
    flash(
      color: feedback.color,
      duration: feedback.flashDuration,
      maxAlpha: feedback.flashAlpha,
      burst: feedback.burst,
    );
  }

  /// 当前活跃脉冲数（测试 / 调试用）。
  int get pulseCount => _pulses.length;

  @override
  void update(double dt) {
    super.update(dt);
    for (final pulse in _pulses) {
      pulse.elapsed += dt;
    }
    _pulses.removeWhere((pulse) => pulse.elapsed >= pulse.duration);
  }

  @override
  void render(Canvas canvas) {
    if (_pulses.isEmpty) return;
    super.render(canvas);
    final screen = Offset.zero & game.size.toSize();
    final center = screen.center;
    final radius = math.min(screen.width, screen.height) * 0.62;
    for (final pulse in _pulses) {
      final t = (pulse.elapsed / pulse.duration).clamp(0.0, 1.0);
      final fade = math.pow(1 - t, 2).toDouble();
      if (pulse.maxAlpha > 0) {
        canvas.drawRect(
          screen,
          Paint()..color = pulse.color.withValues(alpha: pulse.maxAlpha * fade),
        );
      }
      if (pulse.burst) {
        final r = radius * (0.16 + 0.84 * t);
        final alpha = (1 - t) * 0.72;
        canvas.drawCircle(
          center,
          r,
          Paint()
            ..color = pulse.color.withValues(alpha: alpha * 0.32)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
        );
        canvas.drawCircle(
          center,
          r,
          Paint()
            ..color = Colors.white.withValues(alpha: alpha * 0.55)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6,
        );
        if (t < 0.5) {
          canvas.drawCircle(
            center,
            r * 0.56,
            Paint()
              ..color = pulse.color.withValues(alpha: (0.5 - t) * 0.9)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.2,
          );
        }
      }
    }
  }
}

class _ScreenPulse {
  _ScreenPulse({
    required this.color,
    required this.duration,
    required this.maxAlpha,
    required this.burst,
  });

  final Color color;
  final double duration;
  final double maxAlpha;
  final bool burst;
  double elapsed = 0;
}
