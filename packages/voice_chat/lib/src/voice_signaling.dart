/// 语音信令协议与默认 WebSocket 通道。
///
/// 服务端（ygo_voice_server 的 /voice/ws）只做房间管理与信号转发，消息
/// 都是 JSON 文本帧：
/// - 服务端 → 客户端：`peers` / `peer-joined` / `peer-left` / `signal` /
///   `error` / `pong`
/// - 客户端 → 服务端：`{"type":"signal","to":"<成员id>","data":{...}}`
///   （`to` 省略为广播）、`{"type":"ping"}`
library;

import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

/// ICE 服务器条目（`RTCConfiguration.iceServers` 元素）。
class VoiceIceServer {
  const VoiceIceServer({required this.urls, this.username, this.credential});

  final List<String> urls;
  final String? username;
  final String? credential;

  factory VoiceIceServer.fromJson(Map<String, dynamic> json) {
    final rawUrls = json['urls'];
    final urls = rawUrls is String
        ? <String>[rawUrls]
        : (rawUrls as List<dynamic>? ?? const <dynamic>[])
              .whereType<String>()
              .toList(growable: false);
    return VoiceIceServer(
      urls: urls,
      username: json['username'] as String?,
      credential: json['credential'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'urls': urls,
    if (username != null) 'username': username,
    if (credential != null) 'credential': credential,
  };
}

/// 服务端下发的信令消息。
class VoiceSignalMessage {
  const VoiceSignalMessage._({
    required this.type,
    this.self,
    this.peers = const <String>[],
    this.iceServers = const <VoiceIceServer>[],
    this.peer,
    this.from,
    this.data,
    this.error,
    this.fatal = false,
  });

  /// `peers` / `peer-joined` / `peer-left` / `signal` / `error` / `pong`。
  final String type;
  final String? self;
  final List<String> peers;
  final List<VoiceIceServer> iceServers;
  final String? peer;
  final String? from;
  final Map<String, dynamic>? data;
  final String? error;
  final bool fatal;

  /// 解析失败（非 JSON / 缺 type）返回 null，由调用方忽略。
  static VoiceSignalMessage? tryParse(String raw) {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return null;
    }
    if (decoded is! Map<String, dynamic>) return null;
    final type = decoded['type'];
    if (type is! String || type.isEmpty) return null;
    final rawPeers = decoded['peers'];
    final rawIce = decoded['iceServers'];
    return VoiceSignalMessage._(
      type: type,
      self: decoded['self'] as String?,
      peers: rawPeers is List<dynamic>
          ? rawPeers.whereType<String>().toList(growable: false)
          : const <String>[],
      iceServers: rawIce is List<dynamic>
          ? rawIce
                .whereType<Map<dynamic, dynamic>>()
                .map(
                  (e) => VoiceIceServer.fromJson(
                    e.map((k, v) => MapEntry(k.toString(), v)),
                  ),
                )
                .toList(growable: false)
          : const <VoiceIceServer>[],
      peer: decoded['peer'] as String?,
      from: decoded['from'] as String?,
      data: decoded['data'] is Map<dynamic, dynamic>
          ? (decoded['data'] as Map<dynamic, dynamic>).map(
              (k, v) => MapEntry(k.toString(), v),
            )
          : null,
      error: decoded['error'] as String?,
      fatal: decoded['fatal'] == true,
    );
  }
}

/// 信令通道抽象：默认是 WebSocket，测试可注入内存实现。
abstract interface class VoiceSignalingSocket {
  Stream<String> get messages;
  void send(String data);
  Future<void> close();
}

/// 基于 `web_socket_channel` 的默认信令通道。
class WebSocketVoiceSignalingSocket implements VoiceSignalingSocket {
  WebSocketVoiceSignalingSocket(Uri uri)
    : _channel = WebSocketChannel.connect(uri) {
    // 连接失败会从 messages 流抛出；吞掉 ready 的未处理异常避免 zone 报错。
    unawaited(_channel.ready.then<void>((_) {}, onError: (Object _) {}));
  }

  final WebSocketChannel _channel;

  @override
  Stream<String> get messages => _channel.stream.map(
    (event) => event is String ? event : utf8.decode(event as List<int>),
  );

  @override
  void send(String data) => _channel.sink.add(data);

  @override
  Future<void> close() async {
    try {
      await _channel.sink.close();
    } catch (_) {
      // 已断开时忽略关闭异常。
    }
  }
}
