import 'dart:ui';

/// 每侧独立排队，落地一张才开放该槽的绘制和点击。
class HandDeal {
  int _end = 0;
  int _next = 0;
  double _elapsed = 0;
  static const seconds = .46;
  Offset? deck;
  bool get active => _next < _end;
  int get index => _next;
  double get progress => (_elapsed / seconds).clamp(0.0, 1.0);
  int visible(int total) => active ? _next.clamp(0, total) : total;
  void enqueue(int total, int drawn) {
    if (total <= 0 || drawn <= 0) return;
    if (!active || total < _end) {
      _next = (total - drawn).clamp(0, total);
      _elapsed = 0;
    }
    _end = total;
  }

  void reset() {
    _next = _end = 0;
    _elapsed = 0;
    deck = null;
  }

  void advance(double dt) {
    if (!active || dt <= 0) return;
    _elapsed += dt.clamp(0.0, .08);
    if (_elapsed >= seconds) {
      _next++;
      _elapsed -= seconds;
    }
  }
}
