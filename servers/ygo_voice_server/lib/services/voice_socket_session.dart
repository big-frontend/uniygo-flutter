/// 把一条已升级的 WebSocket 连接接入 [VoiceHub]：解析客户端消息并转发，
/// 连接断开时自动清理成员并通知房间其他成员。
library;

import 'dart:async';
import 'dart:convert';

import 'voice_hub.dart';

/// 单条语音信令 WebSocket 会话。
///
/// 构造即尝试加入房间：成功后会先发出一条 `peers` 消息（含 ICE 配置），
/// 失败（如房间已满）则发送 `error` 并忽略后续数据。
class VoiceSocketSession {
  VoiceSocketSession({
    required VoiceHub hub,
    required String room,
    required String peerId,
    required void Function(Map<String, dynamic> message) send,
    required Stream<dynamic> incoming,
    Iterable<Map<String, dynamic>> iceServers = const [],
    this.maxSignalBytes = 64 * 1024,
  }) : _hub = hub,
       _room = room,
       _peerId = peerId,
       _send = send,
       _peer = VoicePeer(id: peerId, send: send) {
    try {
      final peers = hub.join(room, _peer);
      send({
        'type': 'peers',
        'self': peerId,
        'peers': peers,
        'iceServers': iceServers.toList(growable: false),
      });
    } on VoiceHubException catch (e) {
      _closed = true;
      send({'type': 'error', 'error': e.code, 'fatal': true});
      return;
    }
    _sub = incoming.listen(
      _onData,
      onDone: dispose,
      onError: (Object _) => dispose(),
      cancelOnError: true,
    );
  }

  final VoiceHub _hub;
  final String _room;
  final String _peerId;
  final void Function(Map<String, dynamic> message) _send;
  final VoicePeer _peer;

  /// 单条信令消息大小上限（SDP/ICE 正常仅数 KB）。
  final int maxSignalBytes;

  StreamSubscription<dynamic>? _sub;
  bool _closed = false;

  /// 会话是否已结束（主动断开或加入失败）。
  bool get isClosed => _closed;

  void _onData(dynamic raw) {
    if (_closed) return;
    final String text;
    if (raw is String) {
      text = raw;
    } else if (raw is List<int>) {
      try {
        text = utf8.decode(raw);
      } catch (_) {
        _send({'type': 'error', 'error': 'invalid_payload'});
        return;
      }
    } else {
      _send({'type': 'error', 'error': 'invalid_payload'});
      return;
    }
    if (text.length > maxSignalBytes) {
      _send({'type': 'error', 'error': 'message_too_large'});
      return;
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } catch (_) {
      _send({'type': 'error', 'error': 'invalid_json'});
      return;
    }
    if (decoded is! Map<String, dynamic>) {
      _send({'type': 'error', 'error': 'invalid_message'});
      return;
    }
    switch (decoded['type']) {
      case 'ping':
        _send({'type': 'pong'});
      case 'signal':
        final to = decoded['to'];
        final data = decoded['data'];
        if (data is! Map<String, dynamic> ||
            (to != null && to is! String)) {
          _send({'type': 'error', 'error': 'invalid_signal'});
          return;
        }
        final delivered = _hub.relay(
          _room,
          _peerId,
          to as String?,
          data,
        );
        if (delivered == 0 && to != null && to.isNotEmpty) {
          _send({'type': 'error', 'error': 'peer_not_found', 'to': to});
        }
      default:
        _send({'type': 'error', 'error': 'unsupported_message'});
    }
  }

  /// 断开连接并清理房间成员（幂等）。
  void dispose() {
    if (_closed) return;
    _closed = true;
    _hub.leave(_room, _peerId, only: _peer);
    final sub = _sub;
    _sub = null;
    if (sub != null) unawaited(sub.cancel());
  }
}
