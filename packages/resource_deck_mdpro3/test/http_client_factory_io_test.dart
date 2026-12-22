import 'dart:async';
import 'dart:io';
import 'package:resource_deck_mdpro3/services/http_client/platform.native.dart';
import 'package:test/test.dart';

void main() {
  test('HTTPS 使用标准 TLS 协商，不会向服务器发送明文 HTTP', () async {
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
    final client = createDeckHttpClient();
    addTearDown(client.close);
    await expectLater(
      client.get(Uri.parse('https://127.0.0.1:${server.port}/test')),
      throwsException,
    );
    expect(await firstByte.future.timeout(const Duration(seconds: 3)), 0x16);
  });
  test('HTTP 按传入域名、端口和路径直连，不再改写连接地址', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final subscription = server.listen((request) async {
      expect(request.headers.value('host'), '127.0.0.1:${server.port}');
      expect(request.uri.path, '/api/mdpro3/deck/list');
      request.response.write('ok');
      await request.response.close();
    });
    addTearDown(subscription.cancel);
    final client = createDeckHttpClient();
    addTearDown(client.close);
    final response = await client.get(
      Uri.parse('http://127.0.0.1:${server.port}/api/mdpro3/deck/list'),
    );
    expect(response.statusCode, 200);
    expect(response.body, 'ok');
  });
}
