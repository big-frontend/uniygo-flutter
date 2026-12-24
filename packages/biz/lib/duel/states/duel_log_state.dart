import 'package:flutter/foundation.dart';

import 'duel_notice.dart';

/// 战报上限：超出后丢弃最旧的条目。
const int maxDuelLogs = 200;

enum DuelAction {
  info,
  turn,
  phase,
  draw,
  summon,
  setCard,
  attack,
  chain,
  move,
  lp,
}

@immutable
class DuelLogEntry {
  const DuelLogEntry({
    required this.text,
    required this.turn,
    required this.action,
    this.player,
    this.name,
    this.code,
    this.amount,
  });
  final String text;
  final int turn;
  final DuelAction action;
  final int? player;
  final String? name;
  final int? code;
  final int? amount;
}

/// 对局战报状态：纯展示数据。
///
/// 从 `DuelBoardState` 单独拆出。战报每条消息都会变，若留在场地事实里，
/// 所有 watch 场地的地方都会被战报刷屏重建。拆出来后只有日志抽屉订阅它。
@immutable
class DuelLogState {
  const DuelLogState({
    this.logs = const [],
    this.entries = const [],
    this.notice,
    this.noticeTick = 0,
  });

  final List<String> logs;
  final List<DuelLogEntry> entries;

  /// 非阻塞提醒（MSG_MISSED_EFFECT 等只展示的协议消息）。null = 不显示。
  ///
  /// 归在战报层：它与战报同源——都是「服务端告诉我们发生了什么」的
  /// 只读呈现，不是玩家打开的检视面板；放进 inspector 会让「抬升优先级
  /// 让位」的语义混进检视逻辑里。
  final DuelNotice? notice;

  /// 提醒序号：每次 showNotice 自增，页面按它重播进场动画。
  final int noticeTick;

  DuelLogState copyWith({
    List<String>? logs,
    List<DuelLogEntry>? entries,
    DuelNotice? notice,
    bool clearNotice = false,
    int? noticeTick,
  }) => DuelLogState(
    logs: logs ?? this.logs,
    entries: entries ?? this.entries,
    notice: clearNotice ? null : (notice ?? this.notice),
    noticeTick: noticeTick ?? this.noticeTick,
  );

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DuelLogState &&
        other.logs == logs &&
        other.entries == entries &&
        other.notice == notice &&
        other.noticeTick == noticeTick;
  }

  @override
  int get hashCode => Object.hash(logs, entries, notice, noticeTick);

  @override
  String toString() =>
      'DuelLogState(logs: ${logs.length}, notice: ${notice?.text})';
}
