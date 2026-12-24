import 'dart:async';

import 'package:applog/console.dart' as console;
import 'package:duelink/duelink.dart';

import 'duel_recording.dart';
import 'duel_recording_store.dart';

/// 从消息路由器旁路采集单局录像。
///
/// 只记录回放必需的内容：
/// - 对局开始前的房间握手消息（JOIN_GAME / TYPE_CHANGE / PLAYER_*）作为前缀；
/// - 从 MSG_START 起的全部 STOC_GAME_MSG 原始负载与相对时间。
/// 每局结束（MSG_WIN 被消费）后落盘；中途退出也会尽力保存未完成录像。
class DuelRecorder {
  DuelRecorder({
    required DuelRecordingStore store,
    this.roomName,
    this.canRecord,
  }) : _store = store;

  final DuelRecordingStore _store;
  final String? roomName;
  final bool Function()? canRecord;
  bool get _enabled => canRecord?.call() ?? true;
  final List<DuelRecordingMessage> _prefix = [];
  final List<DuelRecordingMessage> _messages = [];
  DateTime? _startedAt;
  bool _active = false;
  bool _observer = false;
  PlayerType? _selfType;
  bool _prefixSealed = false;

  void onMessage(YgoStocMsg msg) {
    final typeChange = msg.typeChange;
    if (typeChange != null) {
      _selfType = typeChange.selfType;
      if (!typeChange.selfType.isDuelist) discardCurrent();
      // 每局使用最新身份，避免观战后入座的录像仍以观众视角恢复。
      _prefix.removeWhere((entry) => entry.protoId == STOC_TYPE_CHANGE);
      if (_prefix.length < 64) _add(msg, 0, prefix: true);
      return;
    }
    final game = msg.gameMsg;
    if (game != null) {
      if (game.innerMsg == null) return;
      if (game.func == MSG_START) {
        if (_active) {
          _finishIncomplete();
        }
        _prefixSealed = true;
        _observer =
            (game.innerMsg is MsgStart &&
                (game.innerMsg as MsgStart).isObserver) ||
            (_selfType != null && !_selfType!.isDuelist);
        discardCurrent();
        if (_observer || !_enabled) return;
        _startedAt = DateTime.now();
        _active = true;
        _messages
          ..clear()
          ..addAll(_prefix);
        _add(msg, 0);
        return;
      }
      if (!_enabled) discardCurrent();
      if (!_active || _startedAt == null) return;
      final offset = DateTime.now().difference(_startedAt!).inMilliseconds;
      _add(msg, offset);
      return;
    }
    if (_active) return;
    if (_prefixSealed) return;
    switch (msg.protoId) {
      case STOC_JOIN_GAME:
      case STOC_HS_PLAYER_ENTER:
      case STOC_HS_PLAYER_CHANGE:
      case STOC_HS_WATCH_CHANGE:
        if (_prefix.length < 64) {
          _add(msg, 0, prefix: true);
        }
        break;
    }
  }

  /// 关闭录制时丢弃当前片段，重新开启后从下一局开始，避免生成不完整回放。
  void discardCurrent() {
    _active = false;
    _startedAt = null;
    _messages.clear();
  }

  void _add(YgoStocMsg msg, int offsetMs, {bool prefix = false}) {
    try {
      final payload = msg.encode();
      if (payload.isEmpty) return;
      final entry = DuelRecordingMessage(
        protoId: msg.protoId,
        payload: payload,
        offsetMs: offsetMs,
      );
      if (prefix) {
        _prefix.add(entry);
      } else {
        _messages.add(entry);
      }
    } catch (e) {
      console.log('DuelRecorder encode skipped ${msg.protoId}: $e');
    }
  }

  /// 对局正常结束（路由器分发完 MSG_WIN 后调用）。
  DuelRecording? finishOnWin({
    required bool didWin,
    required String selfName,
    required String opponentName,
    required int? winPlayer,
    required int? reason,
    required int turnCount,
  }) {
    if (!_active) return null;
    return _finish(
      didWin: didWin,
      selfName: selfName,
      opponentName: opponentName,
      winPlayer: winPlayer,
      reason: reason,
      turnCount: turnCount,
      finished: true,
    );
  }

  /// 房间销毁/中途退出：保存当前片段，列表标记「未完成」。
  void finishIncomplete() => _finishIncomplete();

  void _finishIncomplete() {
    if (!_active) return;
    _finish(
      didWin: false,
      selfName: '自己',
      opponentName: '对手',
      winPlayer: null,
      reason: null,
      turnCount: 0,
      finished: false,
    );
  }

  DuelRecording? _finish({
    required bool didWin,
    required String selfName,
    required String opponentName,
    required int? winPlayer,
    required int? reason,
    required int turnCount,
    required bool finished,
  }) {
    if (!_enabled) {
      discardCurrent();
      return null;
    }
    _active = false;
    final startedAt = _startedAt;
    final messages = _messages.isEmpty
        ? const <DuelRecordingMessage>[]
        : List<DuelRecordingMessage>.unmodifiable(_messages);
    _messages.clear();
    _startedAt = null;
    if (startedAt == null || messages.isEmpty) return null;
    final durationMs = messages.last.offsetMs;
    final hasNames = selfName != '自己' || opponentName != '对手';
    final title = hasNames
        ? '$selfName vs $opponentName'
        : (roomName?.trim().isNotEmpty == true ? roomName!.trim() : '决斗录像');
    final recording = DuelRecording(
      id: '${startedAt.microsecondsSinceEpoch}',
      title: title,
      roomName: roomName,
      createdAt: startedAt,
      durationMs: durationMs,
      selfName: selfName,
      opponentName: opponentName,
      didWin: didWin,
      finished: finished,
      isObserver: _observer,
      winPlayer: winPlayer,
      reason: reason,
      turnCount: turnCount,
      messages: messages,
    );
    if (finished) lastCompletedDuelRecording.value = recording;
    unawaited(
      _store.save(recording).catchError((Object e) {
        console.log('DuelRecorder save failed: $e');
      }),
    );
    return recording;
  }
}
