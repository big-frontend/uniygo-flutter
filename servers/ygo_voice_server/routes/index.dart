import 'package:dart_frog/dart_frog.dart';

/// 服务自述：语音信令服务的端点清单。
Response onRequest(RequestContext context) {
  return Response.json(
    body: {
      'service': 'ygo_voice_server',
      'endpoints': {
        'voice': [
          'GET /voice/config',
          'WS /voice/ws?room=&peer=',
        ],
      },
    },
  );
}
