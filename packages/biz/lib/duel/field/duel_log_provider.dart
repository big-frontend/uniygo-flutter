import 'dart:async';

import 'package:applog/console.dart' as console;
import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'duel_board_provider.dart';
import 'duel_status_provider.dart';
import '../states/duel_log_state.dart';
import '../states/duel_notice.dart';

part 'duel_log_provider.g.dart';

/// 战报 + 顶部提醒 Notifier。
///
/// 两者都是「服务端事件的只读呈现」，不参与任何对局判定：
/// - 战报：留痕，进抽屉可回看（[DuelLogState.logs]）；
/// - 提醒：瞬时报文，浮在场地顶部 2.4 秒自动消失（[DuelLogState.notice]）。
/// 提醒原本挂在 inspector（检视面板）上，但检视是「玩家自己打开的只读面板」，
/// 与「服务器推给我们的一条提示」不是一回事，故归位到本层。
@Riverpod(keepAlive: true)
class DuelLogNotifier extends _$DuelLogNotifier {
  /// 顶部提醒的自动消失定时器（新提醒会重置）。
  Timer? _noticeTimer;

  @override
  DuelLogState build() {
    ref.onDispose(() {
      _noticeTimer?.cancel();
      _noticeTimer = null;
    });
    return const DuelLogState();
  }

  // ── 非阻塞提醒 ──

  /// 显示一条非阻塞提醒，2.4 秒后自动消失；新提醒会顶掉旧提醒。
  ///
  /// 与 [addLog] 的分工：战报是「留痕」（进抽屉可回看），提醒是
  /// 「瞬时报文」（浮在场地顶部、自动消失）。两者都是服务端事件的只读
  /// 呈现，所以放在同一层。
  void showNotice(String text, {DuelNoticeKind kind = DuelNoticeKind.info}) {
    if (text.isEmpty) return;
    _noticeTimer?.cancel();
    final nextId = (state.notice?.id ?? 0) + 1;
    state = state.copyWith(
      notice: DuelNotice(id: nextId, text: text, kind: kind),
      noticeTick: state.noticeTick + 1,
    );
    _noticeTimer = Timer(const Duration(milliseconds: 2400), dismissNotice);
  }

  void dismissNotice() {
    _noticeTimer?.cancel();
    _noticeTimer = null;
    if (state.notice == null) return;
    state = state.copyWith(clearNotice: true);
  }

  /// 追加一条战报。
  ///
  /// [player] 非空时按引擎玩家编号解析出玩家名做前缀——名字解析需要
  /// 座位锚点（board）与玩家列表/回合数（status），这里只 read 不 watch。
  void addLog(
    String log, {
    int? player,
    DuelAction action = DuelAction.info,
    int? code,
    int? amount,
  }) {
    final hud = ref.read(duelStatusProvider);
    final name = player == null
        ? null
        : ref
              .read(duelBoardProvider)
              .playerNameOf(player, hud.players, turnCount: hud.turnCount);
    final text = name == null ? log : '$name $log';
    if (kDebugMode) console.log('Duel log: $text');
    final entry = DuelLogEntry(
      text: log,
      turn: hud.turnCount,
      action: action,
      player: player,
      name: name,
      code: code,
      amount: amount,
    );
    List<T> append<T>(List<T> values, T next) => [
      ...values.skip(
        values.length >= maxDuelLogs ? values.length - maxDuelLogs + 1 : 0,
      ),
      next,
    ];
    state = state.copyWith(
      logs: append(state.logs, text),
      entries: append(state.entries, entry),
    );
  }
}
