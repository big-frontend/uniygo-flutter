import 'dart:async';
import 'dart:io';
import 'package:resource_deck_mdpro3/services/http_client_factory_io.dart';
import 'package:test/test.dart';

void main() {
  test('HTTPS 自定义连接先协商 TLS，不会向服务器发送明文 HTTP', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    final firstByte = Completer<int>();
    final subscription = server.listen((socket) {
      socket.listen((bytes) {
        if (!firstByte.isCompleted) firstByte.complete(bytes.first);
        socket.destroy();
      });
    });
    addTearDown(subscription.cancel);
    final client = createDeckHttpClient(
      connect: (_, _) =>
          Socket.startConnect(InternetAddress.loopbackIPv4, server.port),
    );
    addTearDown(client.close);
    await expectLater(
      client.get(Uri.parse('https://zgai.tech:38443/test')),
      throwsException,
    );
    expect(await firstByte.future.timeout(const Duration(seconds: 3)), 0x16);
  });
  for (final entry in [
    ('https://zgai.tech:38443/api/mdpro3/deck/list', 'rarnu.xyz', 38443),
    ('https://zgai.tech/other', 'zgai.tech', 443),
    ('https://example.test:8443/api/mdpro3/deck/list', 'example.test', 8443),
  ]) {
    test('连接 ${entry.$1} 使用 ${entry.$2}，自建服务不受影响', () async {
      final calls = <(String, int)>[];
      final client = createDeckHttpClient(
        connect: (host, port) async {
          calls.add((host, port));
          throw const SocketException('test connection');
        },
      );
      addTearDown(client.close);
      await expectLater(client.get(Uri.parse(entry.$1)), throwsException);
      expect(calls, [(entry.$2, entry.$3)]);
    });
  }
}
