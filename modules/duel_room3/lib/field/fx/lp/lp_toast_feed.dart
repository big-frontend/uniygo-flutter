import 'package:biz/duel/states/duel_status_state.dart';

/// LP toast 当前条目：某一侧合并后的累计 delta、类型与已播放时长。
///
/// 为什么 [delta] / [age] 是可变字段而不是不可变值对象：合并窗口内同侧
/// 同类型的事件只是把数字改大、计时清零；如果每次重建对象，组件手里
/// 已经拿到的引用立刻失效，动画令牌、贴图缓存的关系都要跟着重建。
/// 原地改的话，组件每帧读到的永远是最新值，对象身份也保持稳定。
class LpToastEntry {
  LpToastEntry({
    required this.player,
    required this.delta,
    required this.kind,
    this.age = Duration.zero,
  });

  /// 引擎玩家编号（0/1），决定这条 toast 挂在哪一侧的锚点上。
  final int player;

  /// 合并后的带符号变动值（伤害/支付为负，回复为正；set 为新旧差值）。
  int delta;

  /// 变动类型：决定颜色（damage/pay 红、recover 绿、set 青）与中文标签。
  final LpChangeKind kind;

  /// 本条条目已播放时长；合并时清零（即"计时重置"）。
  Duration age;

  @override
  String toString() =>
      'LpToastEntry(player:$player delta:$delta kind:$kind '
      'age:${age.inMilliseconds}ms)';
}

/// 单侧 LP 变动 toast 的合并器（纯 Dart，可单测；组件只读它渲染）。
///
/// 语义移植自 `duel_room1/lib/field/fx/lp_toast_feed.dart`，
/// 只改了两处，都是为了 3D 表现层：
/// - 以 player 为键各存一条（room1 是每个 Toast 组件只负责一侧），这样
///   3D 里一个组件就能同时驱动双方牌面，不必挂两个组件、读两份快照；
/// - [tick] 用 double dt（与 flame 的 update(dt) 同单位）并**返回存活
///   条目**，组件不必再持有一份 age 副本，少一处可能不同步的状态。
///
/// 合并规则（与 room1 逐条一致）：
/// - 同 player 同 kind 且距上条事件的间隔 ≤ [mergeWindow] → delta 累加、
///   age 清零（"计时重置"）；
/// - 同 player 异 kind（罕见，如支付后紧跟伤害）→ 最新事件直接替换；
/// - 距上条事件超过 [mergeWindow] → 同样作为新条目替换；
/// - 一个 player 同时最多一条，存活 [lifetime] 后由 [tick] 丢弃。
///
/// 注意：age 同时承担"距上条事件过了多久"——它在 push 时清零、之后随
/// 时间累加，所以合并窗口直接用 age 判定，不需要第二个计时器。
class LpToastFeed {
  LpToastFeed({this.mergeWindow = const Duration(milliseconds: 800)});

  /// 同 kind 合并窗口：窗口内连续掉血合并成一个不断变大的数字，
  /// 而不是刷屏（设计上同一次连锁的多段伤害要读成一个总数）。
  final Duration mergeWindow;

  /// 单条 toast 的总存活时长（毫秒）。
  ///
  /// 组件动画（弹入 150ms + 停留 + 上飘淡出 350ms）总长与它同源：
  /// 条目被丢弃的那一帧，牌面刚好淡到全透明。改时长只改这里。
  static const int lifetimeMs = 1400;

  /// 单条 toast 的总存活时长。
  static const Duration lifetime = Duration(milliseconds: lifetimeMs);

  /// 同上，换算成秒（组件补间按秒计时）。
  static const double lifetimeSeconds = lifetimeMs / 1000;

  /// player → 当前条目（Map 的插入序 = 首次出现的顺序，无实际语义）。
  final Map<int, LpToastEntry> _entries = {};

  /// 当前存活的条目（按 player 升序，供组件在装配时补播）。
  List<LpToastEntry> get entries => _snapshot();

  /// 摄入一条 LP 变动事件，返回该侧合并后的当前条目（永不为 null）。
  ///
  /// 返回 nullable 是为了与调用方的"可能无事可做"分支对齐（例如同一帧
  /// 里被后续事件顶掉时，调用方可以直接跳过）。
  LpToastEntry? push(LpChangeEvent event) {
    final previous = _entries[event.player];
    final LpToastEntry entry;
    if (previous != null &&
        previous.kind == event.kind &&
        previous.age <= mergeWindow) {
      // 合并：只改数字和计时，玩家/类型/对象身份都沿用。
      previous
        ..delta += event.delta
        ..age = Duration.zero;
      entry = previous;
    } else {
      // 替换：新类型或已过窗口——同侧永远只留最新的一条。
      entry = LpToastEntry(
        player: event.player,
        delta: event.delta,
        kind: event.kind,
      );
      _entries[event.player] = entry;
    }
    return entry;
  }

  /// 时钟推进（由组件 update(dt) 驱动），返回当前存活条目。
  ///
  /// dt 非正时只做快照不推进：暂停/首帧 dt=0 不应该让动画白跳。
  List<LpToastEntry> tick(double dt) {
    if (_entries.isEmpty) return const <LpToastEntry>[];
    if (dt > 0) {
      final step = Duration(
        microseconds: (dt * Duration.microsecondsPerSecond).round(),
      );
      final expired = <int>[];
      for (final entry in _entries.values) {
        entry.age += step;
        // >= 而不是 >：与组件动画的最后一帧对齐（t=1 时淡出已结束）。
        if (entry.age >= lifetime) expired.add(entry.player);
      }
      for (final player in expired) {
        _entries.remove(player);
      }
    }
    return _snapshot();
  }

  /// 清空（新一局开始 / 快照 tick 回退时调用）。
  void clear() => _entries.clear();

  /// 快照：拷贝一份并按 player 升序，调用方顺序稳定（同侧最多一条）。
  List<LpToastEntry> _snapshot() {
    if (_entries.isEmpty) return const <LpToastEntry>[];
    return _entries.values.toList()
      ..sort((a, b) => a.player.compareTo(b.player));
  }
}
