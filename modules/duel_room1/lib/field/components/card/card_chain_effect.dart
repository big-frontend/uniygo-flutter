/// 卡片连锁角标存活计时与淡出动效：
/// 序号消失后停留 1s，再在 0.3s 内淡出并自动清除。
class CardChainEffect {
  int? _sequence;
  double? _clearAt;
  double _time = 0;

  int? get sequence => _sequence;

  set sequence(int? value) {
    if (value == _sequence) return;
    if (value != null) {
      // 徽标首次出现时从零开始计时（update 只在徽标存活期推进时钟）。
      if (_sequence == null) _time = 0;
      _sequence = value;
      _clearAt = null;
    } else {
      _clearAt ??= _time;
    }
  }

  /// 离场时不把旧角标的淡出动画留给下一张卡。
  void clearImmediately() {
    _sequence = null;
    _clearAt = null;
    _time = 0;
  }

  void update(double dt) {
    if (_sequence != null) _time += dt;
  }

  /// 当前要绘制的序号与透明度；到期后清空并返回 null。
  ({int order, double alpha})? sample() {
    final order = _sequence;
    if (order == null) return null;
    var alpha = 1.0;
    final clearAt = _clearAt;
    if (clearAt != null) {
      const linger = 1.0;
      const fade = 0.3;
      final elapsed = _time - clearAt;
      if (elapsed >= linger + fade) {
        _sequence = null;
        _clearAt = null;
        return null;
      }
      if (elapsed > linger) alpha = 1.0 - (elapsed - linger) / fade;
    }
    return (order: order, alpha: alpha);
  }
}
