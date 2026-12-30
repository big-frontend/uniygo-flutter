/// 语音端点单测：/voice/config 与 /voice/ws 的参数校验 / 方法校验。
library;

import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:mocktail/mocktail.dart';
import 'package:test/test.dart';
import 'package:ygo_voice_server/services/voice_hub.dart';

import '../../routes/voice/config.dart' as voice_config;
import '../../routes/voice/ws.dart' as voice_ws;

class _MockRequestContext extends Mock implements RequestContext {}

void main() {
  RequestContext ctx(
    String method,
    String path, {
    VoiceHub? hub,
  }) {
    final context = _MockRequestContext();
    when(() => context.request).thenReturn(
      Request(method, Uri.parse('http://localhost$path')),
    );
    if (hub != null) {
      when(() => context.read<VoiceHub>()).thenReturn(hub);
    }
    return context;
  }

  group('GET /voice/config', () {
    test('返回 ICE 服务器与信令路径', () async {
      final resp = await voice_config.onRequest(ctx('GET', '/voice/config'));
      expect(resp.statusCode, HttpStatus.ok);
      final body = await resp.json() as Map<String, dynamic>;
      expect(body['signalPath'], '/voice/ws');
      expect(body['maxPeersPerRoom'], 4);
      final servers = body['iceServers'] as List<dynamic>;
      expect(servers, isNotEmpty);
      expect(
        (servers.first as Map<String, dynamic>)['urls'],
        isA<List<dynamic>>(),
      );
    });

    test('非 GET 返回 405', () async {
      final resp = await voice_config.onRequest(
        ctx('POST', '/voice/config'),
      );
      expect(resp.statusCode, HttpStatus.methodNotAllowed);
    });
  });

  group('GET /voice/ws', () {
    test('缺少 room / peer 返回 400', () async {
      final resp = await voice_ws.onRequest(
        ctx('GET', '/voice/ws', hub: VoiceHub()),
      );
      expect(resp.statusCode, HttpStatus.badRequest);
    });

    test('room / peer 含非法字符返回 400', () async {
      final resp = await voice_ws.onRequest(
        ctx('GET', '/voice/ws?room=bad%20room&peer=a', hub: VoiceHub()),
      );
      expect(resp.statusCode, HttpStatus.badRequest);
    });

    test('非 GET 返回 405', () async {
      final resp = await voice_ws.onRequest(
        ctx('POST', '/voice/ws?room=r&peer=p', hub: VoiceHub()),
      );
      expect(resp.statusCode, HttpStatus.methodNotAllowed);
    });

    test('参数合法但非 WebSocket 升级请求：交给 shelf_web_socket 返回 404', () async {
      final resp = await voice_ws.onRequest(
        ctx('GET', '/voice/ws?room=room-1&peer=a', hub: VoiceHub()),
      );
      expect(resp.statusCode, HttpStatus.notFound);
    });
  });
}
