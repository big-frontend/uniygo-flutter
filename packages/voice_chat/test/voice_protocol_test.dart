import 'package:flutter_test/flutter_test.dart';
import 'package:voice_chat/voice_chat.dart';

void main() {
  group('VoiceEndpoint', () {
    test('http/https 自动转换成 ws/wss，并补 /voice/ws 路径', () {
      final http = VoiceEndpoint.fromBase(Uri.parse('http://192.168.1.5:8080'));
      expect(http.signalUrl.toString(), 'ws://192.168.1.5:8080/voice/ws');

      final https = VoiceEndpoint.fromBase(
        Uri.parse('https://voice.example.com'),
      );
      expect(https.signalUrl.toString(), 'wss://voice.example.com/voice/ws');
    });

    test('已有自定义路径不覆盖', () {
      final endpoint = VoiceEndpoint.fromBase(
        Uri.parse('wss://example.com/custom/signal'),
      );
      expect(
        endpoint.signalUrl.toString(),
        'wss://example.com/custom/signal',
      );
    });

    test('非 ws/http 协议抛 ArgumentError', () {
      expect(
        () => VoiceEndpoint.fromBase(Uri.parse('ftp://example.com')),
        throwsArgumentError,
      );
    });

    test('connectUri 带 room / peer / 可选 token', () {
      final endpoint = VoiceEndpoint.fromBase(
        Uri.parse('https://example.com'),
        token: 'secret',
      );
      final uri = endpoint.connectUri(room: 'room-1', peer: 'peer-a');
      expect(uri.scheme, 'wss');
      expect(uri.path, '/voice/ws');
      expect(uri.queryParameters['room'], 'room-1');
      expect(uri.queryParameters['peer'], 'peer-a');
      expect(uri.queryParameters['token'], 'secret');
    });

    test('token 为空时不带 token 参数', () {
      final endpoint = VoiceEndpoint.fromBase(Uri.parse('ws://127.0.0.1:8080'));
      final uri = endpoint.connectUri(room: 'r', peer: 'p');
      expect(uri.queryParameters.containsKey('token'), isFalse);
    });
  });

  group('VoiceSignalMessage', () {
    test('解析 peers 消息（含自成员、已有成员、ICE 服务器）', () {
      final message = VoiceSignalMessage.tryParse(
        '{"type":"peers","self":"b","peers":["a"],'
        '"iceServers":[{"urls":["stun:stun.example:3478"]},'
        '{"urls":"turn:turn.example:3478","username":"u","credential":"c"}]}',
      );
      expect(message, isNotNull);
      expect(message!.type, 'peers');
      expect(message.self, 'b');
      expect(message.peers, ['a']);
      expect(message.iceServers, hasLength(2));
      expect(message.iceServers.first.urls, ['stun:stun.example:3478']);
      expect(message.iceServers.last.urls, ['turn:turn.example:3478']);
      expect(message.iceServers.last.username, 'u');
      expect(message.iceServers.last.credential, 'c');
    });

    test('解析 signal 消息保留 from 与 data', () {
      final message = VoiceSignalMessage.tryParse(
        '{"type":"signal","from":"a","data":{"kind":"offer","sdp":"v=0"}}',
      );
      expect(message!.from, 'a');
      expect(message.data!['kind'], 'offer');
      expect(message.data!['sdp'], 'v=0');
    });

    test('解析 error fatal 标记', () {
      final message = VoiceSignalMessage.tryParse(
        '{"type":"error","error":"room_full","fatal":true}',
      );
      expect(message!.error, 'room_full');
      expect(message.fatal, isTrue);
    });

    test('非 JSON / 非对象 / 缺 type 返回 null', () {
      expect(VoiceSignalMessage.tryParse('oops'), isNull);
      expect(VoiceSignalMessage.tryParse('[1,2]'), isNull);
      expect(VoiceSignalMessage.tryParse('{"foo":1}'), isNull);
    });
  });

  group('VoiceIceServer', () {
    test('urls 支持字符串或数组，toJson 往返一致', () {
      final single = VoiceIceServer.fromJson({
        'urls': 'stun:a:3478',
      });
      expect(single.urls, ['stun:a:3478']);
      expect(single.toJson(), {
        'urls': ['stun:a:3478'],
      });

      final turn = VoiceIceServer.fromJson({
        'urls': ['turn:a:3478?transport=udp'],
        'username': 'u',
        'credential': 'c',
      });
      expect(turn.toJson(), {
        'urls': ['turn:a:3478?transport=udp'],
        'username': 'u',
        'credential': 'c',
      });
    });
  });
}
