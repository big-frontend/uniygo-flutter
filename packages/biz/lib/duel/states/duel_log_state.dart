import 'package:flutter/foundation.dart';



/// 战报上限：超出后丢弃最旧的条目。
const int maxDuelLogs = 200;

/// 对局战报状态：纯展示数据。
///
/// 从 `DuelBoardState` 单独拆出。战报每条消息都会变，若留在场地事实里，
/// 所有 watch 场地的地方都会被战报刷屏重建。拆出来后只有日志抽屉订阅它。
@immutable
class DuelLogState {
  const DuelLogState({this.logs = const []});

  final List<String> logs;

  DuelLogState copyWith({List<String>? logs}) =>
      DuelLogState(logs: logs ?? this.logs);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DuelLogState && other.logs == logs;
  }

  @override
  int get hashCode => logs.hashCode;

  @override
  String toString() => 'DuelLogState(logs: ${logs.length})';
}
