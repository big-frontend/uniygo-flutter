import 'dart:io';

import 'package:dart_frog/dart_frog.dart';

import 'package:ygo_voice_server/http_utils.dart';
import 'package:ygo_voice_server/services/voice_ice_config.dart';

/// GET /voice/config：返回语音通话使用的 ICE 服务器与信令路径。
///
/// 客户端在 WebSocket 握手的 `peers` 消息里也会收到同样的 `iceServers`；
/// 该端点用于排查配置或给非默认客户端探测。
Response onRequest(RequestContext context) {
  if (context.request.method != HttpMethod.get) {
    return jsonError(HttpStatus.methodNotAllowed, 'Method not allowed');
  }
  return Response.json(
    body: {
      'iceServers': buildIceServers(Platform.environment),
      'signalPath': '/voice/ws',
      'maxPeersPerRoom': 4,
    },
  );
}
