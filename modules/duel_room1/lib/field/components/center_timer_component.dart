import 'package:flame/components.dart';
import 'package:flutter/material.dart';
import 'package:duel_room1/theme/duel_theme.dart';

import '../duel_field_game.dart';

/// 场地正中央计时器：仅显示当前回合方的剩余时间（MM:SS）。
///
/// 位置固定在世界原点——两个 EMZ 槽位（x=±84，半宽 34 → 内沿 ±50）
/// 之间的空位正中，88 宽的底板不压任何槽位。
///
/// 数据每帧直读 [DuelFieldGame.status]（selfTimeLeft /
/// opponentTimeLeft 由 TIME_LIMIT 推送）；为 0（未下发）时隐藏。
/// ≤30s 变红，否则金色（对齐旧 widget PhaseBar 语义）。
class CenterTimerComponent extends PositionComponent
    with HasGameReference<DuelFieldGame> {
  CenterTimerComponent()
    : super(anchor: Anchor.center, size: Vector2(_width, _height));

  static const _width = 88.0;
  static const _height = 30.0;

  static const _urgentColor = Color(0xFFFF4D4D);
  static const _normalColor = DuelTheme.gold;

  static final _backdropPaint = Paint()
    ..color = Colors.black.withValues(alpha: 0.55);

  static TextPaint _textPaint(Color color) => TextPaint(
    style: TextStyle(
      color: color,
      fontSize: 15,
      fontWeight: FontWeight.w900,
      fontFamily: 'Orbitron',
      letterSpacing: 1.2,
    ),
  );

  static final _normalTextPaint = _textPaint(_normalColor);
  static final _urgentTextPaint = _textPaint(_urgentColor);

  /// 计时文字使用 Flame 内置 [TextComponent]；圆角底板和状态色描边仍由
  /// 本组件 Canvas 自绘。
  late final TextComponent<TextPaint> _timeText = TextComponent<TextPaint>(
    text: '',
    textRenderer: _normalTextPaint,
    anchor: Anchor.center,
    position: Vector2(_width / 2, _height / 2),
  );

  bool _lastUrgent = false;

  static String _format(int totalSeconds) {
    final m = totalSeconds ~/ 60;
    final s = totalSeconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    add(_timeText);
  }

  /// 将当前回合剩余时间同步给 [TextComponent]；文本/颜色不变时跳过更新，
  /// 避免每帧重新排版。
  void _syncTimeText() {
    final status = game.statusState;
    final seconds = status.currentPlayer == game.boardState.myController
        ? status.selfTimeLeft
        : status.opponentTimeLeft;
    if (seconds <= 0) {
      if (_timeText.text.isNotEmpty) _timeText.text = '';
      return;
    }
    final urgent = seconds <= 30;
    if (urgent != _lastUrgent) {
      _lastUrgent = urgent;
      _timeText.textRenderer = urgent ? _urgentTextPaint : _normalTextPaint;
    }
    final label = _format(seconds);
    if (_timeText.text != label) _timeText.text = label;
  }

  @override
  void update(double dt) {
    super.update(dt);
    _syncTimeText();
  }

  @override
  void render(Canvas canvas) {
    final status = game.statusState;
    final seconds = status.currentPlayer == game.boardState.myController
        ? status.selfTimeLeft
        : status.opponentTimeLeft;
    if (seconds <= 0) return;

    final urgent = seconds <= 30;
    final color = urgent ? _urgentColor : _normalColor;

    final rect = RRect.fromRectAndRadius(
      Offset.zero & size.toSize(),
      const Radius.circular(_height / 2),
    );
    canvas.drawRRect(rect, _backdropPaint);
    canvas.drawRRect(
      rect,
      Paint()
        ..color = color.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }
}
