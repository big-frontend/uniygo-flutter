import 'dart:math' as math;

import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/duel/states/duel_board_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../duel_3d_game.dart';

/// r3 的 3D 关系视觉层：把共享的 [DuelBoardState.effectTargetKeys] /
/// [DuelBoardState.cardLinks] 投影到 Flutter 叠层上绘制。
///
/// 不改变 3D 场景节点/拾取，只做屏幕空间覆盖：
/// - 目标环：橙色圆角括号，持续呼吸
/// - 取对象：青色曲线箭头
/// - 装备：金色虚线 + 菱形端点
/// - 关系消息瞬时脉冲：跟随 relationTick 闪烁
class FieldRelationOverlay3D extends ConsumerStatefulWidget {
  const FieldRelationOverlay3D({super.key, required this.game});

  final Duel3DGame game;

  @override
  ConsumerState<FieldRelationOverlay3D> createState() =>
      _FieldRelationOverlay3DState();
}

class _FieldRelationOverlay3DState extends ConsumerState<FieldRelationOverlay3D>
    with SingleTickerProviderStateMixin<FieldRelationOverlay3D> {
  late final Ticker _ticker;
  final ValueNotifier<int> _frame = ValueNotifier<int>(0);
  Duration _elapsed = Duration.zero;
  Duration _eventStart = Duration.zero;
  int _lastRelationTick = 0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((elapsed) {
      _elapsed = elapsed;
      _frame.value++;
    })..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final board = ref.watch(duelBoardProvider);
    if (board.relationTick < _lastRelationTick) {
      _lastRelationTick = board.relationTick;
      _eventStart = _elapsed;
    } else if (board.relationTick > _lastRelationTick) {
      _lastRelationTick = board.relationTick;
      _eventStart = _elapsed;
    }
    final game = widget.game;
    if (!game.isSceneReady) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _frame,
        builder: (context, _) => CustomPaint(
          painter: _FieldRelationPainter3D(
            game: game,
            board: board,
            time: _elapsed.inMicroseconds / 1000000.0,
            eventAge: (_elapsed - _eventStart).inMicroseconds / 1000000.0,
          ),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _FieldRelationPainter3D extends CustomPainter {
  _FieldRelationPainter3D({
    required this.game,
    required this.board,
    required this.time,
    required this.eventAge,
  });

  final Duel3DGame game;
  final DuelBoardState board;
  final double time;
  final double eventAge;

  static const Color _targetColor = Color(0xFFFFB84D);
  static const Color _cardTargetColor = Color(0xFF00F0FF);
  static const Color _equipColor = Color(0xFFFFD700);
  static const Color _cancelColor = Color(0xFFFF6B6B);

  Rect? _rectOf(String key, Size size) =>
      game.fieldCardScreenRect(key, size);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    if (board.effectTargetKeys.isEmpty &&
        board.cardLinks.isEmpty &&
        !(eventAge >= 0 && eventAge <= 0.65)) {
      return;
    }
    final scale = size.shortestSide / 900.0;
    final sx = scale.clamp(0.65, 1.8);
    final activePulse = eventAge >= 0 && eventAge <= 0.65;
    final event = board.relationEvent;

    // 连线先画，在卡片/目标环下方。
    for (final link in board.cardLinks) {
      final from = _rectOf(link.sourceKey, size);
      final to = _rectOf(link.targetKey, size);
      if (from == null || to == null) continue;
      _paintLink(
        canvas,
        from.center,
        to.center,
        link.kind,
        sx,
        activePulse && event != null &&
            event.sourceKey == link.sourceKey &&
            event.targetKeys.contains(link.targetKey),
      );
    }

    // 持续目标环。
    final pulse = 0.5 + 0.5 * math.sin(time * 4.2);
    for (final key in board.effectTargetKeys) {
      final rect = _rectOf(key, size);
      if (rect == null) continue;
      _paintReticle(
        canvas,
        rect,
        _targetColor.withValues(alpha: 0.62 + 0.28 * pulse),
        1.0 + 0.04 * pulse,
        sx,
      );
    }

    // 当前关系消息的瞬时脉冲（目标变亮/放大，取消时红色闪烁）。
    if (activePulse && event != null) {
      final t = (eventAge / 0.65).clamp(0.0, 1.0);
      final alpha = (1 - t) * 0.85;
      final color = switch (event.type) {
        DuelRelationEventType.becomeTarget => _targetColor,
        DuelRelationEventType.cardTarget => _cardTargetColor,
        DuelRelationEventType.cancelTarget => _cancelColor,
        DuelRelationEventType.equip => _equipColor,
      };
      for (final key in event.targetKeys) {
        final rect = _rectOf(key, size);
        if (rect == null) continue;
        _paintReticle(
          canvas,
          rect,
          color.withValues(alpha: alpha),
          1.0 + 0.22 * t,
          sx,
        );
      }
    }
  }

  void _paintReticle(
    Canvas canvas,
    Rect cardRect,
    Color color,
    double scale,
    double sx,
  ) {
    final rect = Rect.fromCenter(
      center: cardRect.center,
      width: cardRect.width * scale + 12 * sx,
      height: cardRect.height * scale + 12 * sx,
    );
    final rrect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(8 * sx),
    );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0 * sx
      ..strokeCap = StrokeCap.round;
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = color.withValues(alpha: color.a * 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6.0 * sx
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 5 * sx),
    );
    canvas.drawRRect(rrect, paint);

    final bracket = 11.0 * sx;
    final path = Path()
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
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4 * sx
        ..strokeCap = StrokeCap.round,
    );
  }

  void _paintLink(
    Canvas canvas,
    Offset from,
    Offset to,
    DuelCardLinkKind kind,
    double sx,
    bool highlighted,
  ) {
    final isEquip = kind == DuelCardLinkKind.equip;
    final color = isEquip ? _equipColor : _cardTargetColor;
    final alpha = highlighted ? 0.95 : 0.64;
    final delta = to - from;
    final dist = delta.distance;
    if (dist < 1) return;
    final normal = Offset(-delta.dy / dist, delta.dx / dist);
    final bend = math.min(46.0 * sx, dist * 0.18);
    final control = (from + to) / 2 + normal * bend;
    final path = Path()
      ..moveTo(from.dx, from.dy)
      ..quadraticBezierTo(control.dx, control.dy, to.dx, to.dy);

    canvas.drawPath(
      path,
      Paint()
        ..color = color.withValues(alpha: 0.30 * alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8 * sx
        ..strokeCap = StrokeCap.round
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 7 * sx),
    );

    if (isEquip) {
      final metric = path.computeMetrics().first;
      final dashed = Path();
      final step = 10.0 * sx;
      for (double d = 0; d < metric.length; d += step) {
        final end = math.min(d + step * 0.62, metric.length);
        dashed.addPath(metric.extractPath(d, end), Offset.zero);
      }
      canvas.drawPath(
        dashed,
        Paint()
          ..color = color.withValues(alpha: alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4 * sx
          ..strokeCap = StrokeCap.round,
      );
    } else {
      canvas.drawPath(
        path,
        Paint()
          ..color = color.withValues(alpha: alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4 * sx
          ..strokeCap = StrokeCap.round,
      );
    }

    final tangent = to - control;
    final angle = math.atan2(tangent.dy, tangent.dx);
    canvas.save();
    canvas.translate(to.dx, to.dy);
    canvas.rotate(angle);
    if (isEquip) {
      final r = 7.0 * sx;
      canvas.drawPath(
        Path()
          ..moveTo(r, 0)
          ..lineTo(0, r * 0.86)
          ..lineTo(-r, 0)
          ..lineTo(0, -r * 0.86)
          ..close(),
        Paint()..color = color.withValues(alpha: alpha),
      );
      canvas.drawCircle(
        Offset.zero,
        2.2 * sx,
        Paint()..color = const Color(0xFF101827),
      );
    } else {
      canvas.drawPath(
        Path()
          ..moveTo(2 * sx, 0)
          ..lineTo(-11 * sx, 5.5 * sx)
          ..lineTo(-7 * sx, 0)
          ..lineTo(-11 * sx, -5.5 * sx)
          ..close(),
        Paint()..color = color.withValues(alpha: alpha),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _FieldRelationPainter3D oldDelegate) => true;
}
