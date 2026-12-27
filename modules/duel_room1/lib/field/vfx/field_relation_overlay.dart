import 'dart:math' as math;

import 'package:biz/duel/states/duel_board_state.dart';
import 'package:flame/components.dart';
import 'package:flutter/material.dart';
import 'package:duel_room1/theme/duel_theme.dart';

import '../duel_field_game.dart';

/// 场地关系反馈层（世界坐标）：绘制
/// - MSG_BECOME_TARGET 的目标环
/// - MSG_CARD_TARGET 的取对象连线/箭头
/// - MSG_EQUIP 的装备连线
/// - MSG_SHUFFLE_SET_CARD 等一次性槽位脉冲
///
/// 关系事实来自 [DuelBoardState.effectTargetKeys]/[DuelBoardState.cardLinks]，
/// 瞬时事件由 [DuelBoardState.relationEvent] 的 tick 驱动；全部是纯表现，
/// 不参与命中测试。
class FieldRelationOverlay extends PositionComponent
    with HasGameReference<DuelFieldGame> {
  FieldRelationOverlay() : super(priority: 40);

  static const Color _targetColor = DuelTheme.warning;
  static const Color _cardTargetColor = DuelTheme.accent;
  static const Color _equipColor = DuelTheme.gold;
  static const Color _cancelColor = Color(0xFFFF6B6B);

  int _lastRelationTick = 0;
  double _eventBoost = 0;
  final List<_SlotPulse> _slotPulses = [];
  double _time = 0;

  /// 当前活跃槽位脉冲数（测试 / 调试用）。
  int get slotPulseCount => _slotPulses.length;

  /// 供其它回放逻辑触发一次性槽位闪光（盖放换位等）。
  void flashSlots(
    Iterable<String> keys, {
    Color color = _cardTargetColor,
    double duration = 0.55,
  }) {
    for (final key in keys) {
      _slotPulses.add(_SlotPulse(key: key, color: color, duration: duration));
    }
  }

  /// 场景重建后复位事件游标，避免重播历史上一次关系消息的脉冲。
  void prime() {
    _lastRelationTick = game.boardState.relationTick;
    _eventBoost = 0;
    _slotPulses.clear();
  }

  @override
  void update(double dt) {
    super.update(dt);
    _time += dt;
    if (_eventBoost > 0) _eventBoost = (_eventBoost - dt).clamp(0.0, 1.0);
    for (final pulse in _slotPulses) {
      pulse.elapsed += dt;
    }
    _slotPulses.removeWhere((pulse) => pulse.elapsed >= pulse.duration);

    final board = game.boardState;
    if (board.relationTick < _lastRelationTick) {
      _lastRelationTick = board.relationTick;
      _slotPulses.clear();
      _eventBoost = 0;
      return;
    }
    if (board.relationTick > _lastRelationTick) {
      _lastRelationTick = board.relationTick;
      final event = board.relationEvent;
      if (event != null) {
        _eventBoost = 0.45;
        final color = switch (event.type) {
          DuelRelationEventType.becomeTarget => _targetColor,
          DuelRelationEventType.cardTarget => _cardTargetColor,
          DuelRelationEventType.cancelTarget => _cancelColor,
          DuelRelationEventType.equip => _equipColor,
        };
        flashSlots(
          event.targetKeys,
          color: color,
          duration: event.type == DuelRelationEventType.cancelTarget
              ? 0.35
              : 0.6,
        );
      }
    }
  }

  Offset? _centerOf(String key) {
    final pos = game.worldPositionForZoneKey(key);
    if (pos != null) return Offset(pos.x, pos.y);
    // 牌堆/公共区域不是场地 32 槽位，不在这条查询里；按牌堆槽位几何兜底。
    final col0 = DuelFieldLayout.colX[0];
    final col6 = DuelFieldLayout.lastColX;
    final boardPos = switch (key) {
      'self_deck' => Offset(col6, DuelFieldLayout.stY),
      'opp_deck' => Offset(col0, -DuelFieldLayout.stY),
      'self_extra' => Offset(col0, DuelFieldLayout.stY),
      'opp_extra' => Offset(col6, -DuelFieldLayout.stY),
      'self_grave' => Offset(col6, DuelFieldLayout.monsterY),
      'opp_grave' => Offset(col0, -DuelFieldLayout.monsterY),
      'self_removed' => Offset(col0, 0),
      'opp_removed' => Offset(col6, 0),
      _ => null,
    };
    if (boardPos == null) return null;
    return Offset(boardPos.dx * game.columnStretch, boardPos.dy);
  }

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    final board = game.boardState;
    if (board.cardLinks.isEmpty &&
        board.effectTargetKeys.isEmpty &&
        _slotPulses.isEmpty) {
      return;
    }

    // 1. 先画关系连线，避免盖住卡片/目标环。
    for (final link in board.cardLinks) {
      final from = _centerOf(link.sourceKey);
      final to = _centerOf(link.targetKey);
      if (from == null || to == null || from == to) continue;
      _paintLink(canvas, from, to, link.kind);
    }

    // 2. 持续目标环。
    final targetPulse = 0.5 + 0.5 * math.sin(_time * 4.2);
    for (final key in board.effectTargetKeys) {
      final at = _centerOf(key);
      if (at == null) continue;
      _paintTargetReticle(
        canvas,
        at,
        _targetColor.withValues(alpha: 0.62 + 0.28 * targetPulse),
        1.0 + 0.04 * targetPulse,
      );
    }

    // 3. 瞬时槽位脉冲（关系事件 / 盖放换位等）。
    for (final pulse in _slotPulses) {
      final at = _centerOf(pulse.key);
      if (at == null) continue;
      final t = (pulse.elapsed / pulse.duration).clamp(0.0, 1.0);
      final alpha = (1 - t) * 0.78;
      _paintTargetReticle(
        canvas,
        at,
        pulse.color.withValues(alpha: alpha),
        1.0 + 0.28 * t,
      );
    }
  }

  void _paintTargetReticle(
    Canvas canvas,
    Offset center,
    Color color,
    double scale,
  ) {
    final halfW = DuelFieldLayout.slotWidth / 2 + 8;
    final halfH = DuelFieldLayout.slotHeight / 2 + 8;
    final w = halfW * scale;
    final h = halfH * scale;
    final rect = Rect.fromCenter(center: center, width: w * 2, height: h * 2);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    final glow = Paint()
      ..color = color.withValues(alpha: color.a * 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.0
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(10));
    canvas.drawRRect(rrect, glow);
    canvas.drawRRect(rrect, paint);

    // 四角强调括号，和普通选择高亮区分开。
    const bracket = 13.0;
    final brackets = Path()
      ..moveTo(rect.left, rect.top + bracket)
      ..lineTo(rect.left, rect.top)
      ..lineTo(rect.left + bracket, rect.top)
      ..moveTo(rect.right - bracket, rect.top)
      ..lineTo(rect.right, rect.top)
      ..lineTo(rect.right, rect.top + bracket)
      ..moveTo(rect.right, rect.bottom - bracket)
      ..lineTo(rect.right, rect.bottom)
      ..lineTo(rect.right - bracket, rect.bottom)
      ..moveTo(rect.left + bracket, rect.bottom)
      ..lineTo(rect.left, rect.bottom)
      ..lineTo(rect.left, rect.bottom - bracket);
    canvas.drawPath(
      brackets,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round,
    );
  }

  void _paintLink(
    Canvas canvas,
    Offset from,
    Offset to,
    DuelCardLinkKind kind,
  ) {
    final isEquip = kind == DuelCardLinkKind.equip;
    final color = isEquip ? _equipColor : _cardTargetColor;
    final boost = (_eventBoost / 0.45).clamp(0.0, 1.0);
    final baseAlpha = 0.58 + 0.25 * boost;

    final delta = to - from;
    final dist = delta.distance;
    if (dist < 1) return;
    final normal = Offset(-delta.dy / dist, delta.dx / dist);
    final bend = math.min(34.0, dist * 0.18);
    final control = (from + to) / 2 + normal * bend;
    final path = Path()
      ..moveTo(from.dx, from.dy)
      ..quadraticBezierTo(control.dx, control.dy, to.dx, to.dy);

    canvas.drawPath(
      path,
      Paint()
        ..color = color.withValues(alpha: 0.30 * baseAlpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );
    if (isEquip) {
      // 装备关系：金色虚线双线，和取对象箭头区分。
      final metric = path.computeMetrics().first;
      final dashed = Path();
      for (double d = 0; d < metric.length; d += 10) {
        final end = math.min(d + 6, metric.length);
        dashed.addPath(metric.extractPath(d, end), Offset.zero);
      }
      canvas.drawPath(
        dashed,
        Paint()
          ..color = color.withValues(alpha: baseAlpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round,
      );
    } else {
      canvas.drawPath(
        path,
        Paint()
          ..color = color.withValues(alpha: baseAlpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round,
      );
    }

    // 箭头（指向 target）；装备用菱形端点。
    final tangent = (to - control);
    final angle = math.atan2(tangent.dy, tangent.dx);
    canvas.save();
    canvas.translate(to.dx, to.dy);
    canvas.rotate(angle);
    if (isEquip) {
      canvas.drawPath(
        Path()
          ..moveTo(7, 0)
          ..lineTo(0, 6)
          ..lineTo(-7, 0)
          ..lineTo(0, -6)
          ..close(),
        Paint()..color = color.withValues(alpha: baseAlpha),
      );
      canvas.drawCircle(
        Offset.zero,
        2.2,
        Paint()..color = const Color(0xFF101827),
      );
    } else {
      canvas.drawPath(
        Path()
          ..moveTo(2, 0)
          ..lineTo(-11, 5.5)
          ..lineTo(-7, 0)
          ..lineTo(-11, -5.5)
          ..close(),
        Paint()..color = color.withValues(alpha: baseAlpha),
      );
    }
    canvas.restore();
  }
}

class _SlotPulse {
  _SlotPulse({required this.key, required this.color, required this.duration});

  final String key;
  final Color color;
  final double duration;
  double elapsed = 0;
}
