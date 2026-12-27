import 'package:duelink/duelink.dart';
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

String? _destinationPhrase(int toLocation, int toPosition) {
  if (toLocation == CARD_ZONE_GRAVE) return '送入墓地';
  if (toLocation == CARD_ZONE_REMOVED) {
    return (toPosition & POS_FACEUP) != 0 ? '除外' : '里侧除外';
  }
  if (toLocation == CARD_ZONE_HAND) return '加入手牌';
  if (toLocation == CARD_ZONE_DECK) return '返回卡组';
  if (toLocation == CARD_ZONE_EXTRA) return '加入额外卡组';
  return null;
}

String? _returnPhrase(int toLocation) {
  if (toLocation == CARD_ZONE_HAND) return '手牌';
  if (toLocation == CARD_ZONE_DECK) return '卡组';
  if (toLocation == CARD_ZONE_EXTRA) return '额外卡组';
  return null;
}

String _composeMoveLabel(String name, String action, String? destination) {
  final suffix = destination == null || destination.isEmpty
      ? ''
      : '，$destination';
  return '$name $action$suffix';
}

/// 把 `MSG_MOVE` 的 reason / 去向翻译成战报文案。
///
/// 例：
/// - 效果破坏送墓：`电子暗黑世界 被效果破坏，送入墓地`
/// - 战斗破坏除外：`青眼白龙 被战斗破坏，除外`
/// - 解放：`电子龙 被解放`
/// - 返回手牌：`黑魔导女孩 返回手牌`
///
/// 返回 null 表示这条移动不适合写入战报。
String? describeDuelCardMove({
  required String name,
  required int reason,
  required int toLocation,
  required int toPosition,
}) {
  final displayName = name.trim().isEmpty ? '卡片' : name;
  final destination = _destinationPhrase(toLocation, toPosition);

  final destroyKind = reason.destroyKind;
  if (destroyKind != null) {
    final action = switch (destroyKind) {
      CardDestroyKind.effect => '被效果破坏',
      CardDestroyKind.battle => '被战斗破坏',
      CardDestroyKind.cost => '作为代价被破坏',
      CardDestroyKind.other => '被破坏',
    };
    return _composeMoveLabel(displayName, action, destination);
  }

  if (reason.hasReleaseReason) {
    return _composeMoveLabel(displayName, '被解放', null);
  }
  if (reason.hasDiscardReason) {
    return _composeMoveLabel(displayName, '被丢弃', destination);
  }
  if (reason.hasMaterialReason) {
    return _composeMoveLabel(displayName, '作为素材', destination);
  }
  if (reason.hasReturnedReason) {
    final target = _returnPhrase(toLocation);
    if (target != null) return '$displayName 返回$target';
    return destination == null
        ? '$displayName 被返回'
        : '$displayName 被返回，$destination';
  }
  if (reason.hasCostReason && !reason.hasDestroyReason) {
    return _composeMoveLabel(displayName, '作为代价', destination);
  }

  if (destination == null) return null;
  // 默认文案保持旧口径：“送入墓地 / 除外”等。
  return _composeMoveLabel(displayName, destination, null);
}
