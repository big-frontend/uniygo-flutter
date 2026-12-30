import 'dart:convert';
import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:shelf_web_socket/shelf_web_socket.dart' as shelf_ws;

import 'package:ygo_voice_server/http_utils.dart';
import 'package:ygo_voice_server/services/voice_hub.dart';
import 'package:ygo_voice_server/services/voice_ice_config.dart';
import 'package:ygo_voice_server/services/voice_socket_session.dart';

/// 房间号 / 成员 id 允许的字符集：不含空白与控制字符，长度 1~128。
final _validId = RegExp(r'^[A-Za-z0-9_.:-]{1,128}$');

/// GET /voice/ws?room=<房间号>&peer=<成员id>[&token=<可选口令>]
///
/// 升级为 WebSocket 后只转发语音信令（SDP / ICE 候选 / 挂断），不承载音频。
/// 设置环境变量 `VOICE_SIGNAL_TOKEN` 后必须带同值 `token` 才允许连接。
Future<Response> onRequest(RequestContext context) async {
  if (context.request.method != HttpMethod.get) {
    return jsonError(HttpStatus.methodNotAllowed, 'Method not allowed');
  }
  final query = context.request.uri.queryParameters;
  final room = (query['room'] ?? '').trim();
  final peer = (query['peer'] ?? '').trim();
  if (!_validId.hasMatch(room) || !_validId.hasMatch(peer)) {
    return jsonError(
      HttpStatus.badRequest,
      'room 与 peer 必填，且只能包含字母、数字与 _ . : -，长度不超过 128',
    );
  }
  final expectedToken = (Platform.environment['VOICE_SIGNAL_TOKEN'] ?? '')
      .trim();
  if (expectedToken.isNotEmpty && query['token'] != expectedToken) {
    return jsonError(HttpStatus.unauthorized, 'invalid token');
  }

  final hub = context.read<VoiceHub>();
  final iceServers = buildIceServers(Platform.environment);
  // shelf_web_socket 负责校验 Upgrade 头并劫持连接；fromShelfHandler 把
  // shelf handler 适配回 Dart Frog。回调里拿到的是已升级的双向通道。
  final shelfHandler = shelf_ws.webSocketHandler((channel, _) {
    VoiceSocketSession(
      hub: hub,
      room: room,
      peerId: peer,
      iceServers: iceServers,
      incoming: channel.stream,
      send: (message) => channel.sink.add(jsonEncode(message)),
    );
  });
  return fromShelfHandler(shelfHandler)(context);
}
