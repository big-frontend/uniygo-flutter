import 'dart:convert';
import 'dart:typed_data';

import 'package:duelink/duelink.dart';

/// 录像中的一帧服务器消息（原始线协议负载 + 相对首条消息的毫秒偏移）。
class DuelRecordingMessage {
  const DuelRecordingMessage({
    required this.protoId,
    required this.payload,
    required this.offsetMs,
  });

  final int protoId;
  final Uint8List payload;
  final int offsetMs;

  YgoStocMsg decode() => YgoStocMsg.decode(protoId, payload);

  Map<String, dynamic> toJson() => {
    'p': protoId,
    't': offsetMs,
    'd': base64Encode(payload),
  };

  static DuelRecordingMessage fromJson(Map<String, dynamic> json) {
    final data = json['d'];
    if (data is! String) {
      throw const FormatException('录制消息缺少 data');
    }
    return DuelRecordingMessage(
      protoId: (json['p'] as num?)?.toInt() ?? 0,
      offsetMs: (json['t'] as num?)?.toInt() ?? 0,
      payload: base64Decode(data),
    );
  }
}

/// 本地对局录像：带元数据 + 原始 STOC 消息流。
///
/// 回放时把消息按时间顺序重新喂给 [BaseDuelService]/消息路由，
/// 不依赖原服务器或 OCG 内核重演，所以客户端录下的局面可以原样复现。
class DuelRecording {
  const DuelRecording({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.durationMs,
    required this.selfName,
    required this.opponentName,
    required this.didWin,
    required this.finished,
    required this.turnCount,
    required this.messages,
    this.roomName,
    this.isObserver = false,
    this.winPlayer,
    this.reason,
  });

  static const int formatVersion = 1;

  final String id;
  final String title;
  final String? roomName;
  final DateTime createdAt;
  final int durationMs;
  final String selfName;
  final String opponentName;
  final bool didWin;
  final bool finished;
  final bool isObserver;
  final int? winPlayer;
  final int? reason;
  final int turnCount;
  final List<DuelRecordingMessage> messages;

  String get resultLabel {
    if (!finished) return '未完成';
    if (isObserver) {
      if (winPlayer == null) return '观战结束';
      return winPlayer == 0 || winPlayer == 1 ? '观战结束' : '平局';
    }
    if (winPlayer != null && winPlayer != 0 && winPlayer != 1) return '平局';
    return didWin ? '胜利' : '失败';
  }

  Map<String, dynamic> toJson() => {
    'version': formatVersion,
    'id': id,
    'title': title,
    'roomName': roomName,
    'createdAt': createdAt.toIso8601String(),
    'durationMs': durationMs,
    'selfName': selfName,
    'opponentName': opponentName,
    'didWin': didWin,
    'finished': finished,
    'isObserver': isObserver,
    'winPlayer': winPlayer,
    'reason': reason,
    'turnCount': turnCount,
    'messages': [for (final m in messages) m.toJson()],
  };

  static DuelRecording fromJson(Map<String, dynamic> json) {
    final rawMessages = json['messages'];
    if (rawMessages is! List) {
      throw const FormatException('录像缺少 messages');
    }
    final createdAtRaw = json['createdAt'];
    final createdAt = createdAtRaw is String
        ? DateTime.tryParse(createdAtRaw) ??
              DateTime.fromMillisecondsSinceEpoch(0)
        : DateTime.fromMillisecondsSinceEpoch(0);
    return DuelRecording(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '决斗录像').toString(),
      roomName: json['roomName'] as String?,
      createdAt: createdAt,
      durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
      selfName: (json['selfName'] ?? '自己').toString(),
      opponentName: (json['opponentName'] ?? '对手').toString(),
      didWin: json['didWin'] == true,
      finished: json['finished'] != false,
      isObserver: json['isObserver'] == true,
      winPlayer: (json['winPlayer'] as num?)?.toInt(),
      reason: (json['reason'] as num?)?.toInt(),
      turnCount: (json['turnCount'] as num?)?.toInt() ?? 0,
      messages: [
        for (final item in rawMessages)
          if (item is Map<String, dynamic>) DuelRecordingMessage.fromJson(item),
      ],
    );
  }
}
