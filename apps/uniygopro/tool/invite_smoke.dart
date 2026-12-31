// Run from the repository root with dart run apps/uniygopro/tool/invite_smoke.dart.
import 'dart:io';
import 'package:biz/util/duel_invite.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:uniygopro/invite_api.dart';

/// Run a private instance. Only the test client replaces HTTPS with loopback.
Future<void> main() async {
  final dir = await Directory.systemTemp.createTemp('invite-test-');
  final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = socket.port;
  await socket.close();
  const origin = 'https://invite.example.com';
  final process = await Process.start(
    'python3',
    ['servers/duel_invite_server/server.py'],
    environment: {
      'INVITE_ORIGIN': origin,
      'PORT': '$port',
      'INVITE_DB': '${dir.path}/test.db',
    },
    includeParentEnvironment: false,
  );
  process.stderr.listen(stderr.add);
  final local = Uri.parse('http://127.0.0.1:$port/');
  final client = MockClient((request) {
    final uri = local.resolve(request.url.path);
    return request.method == 'POST'
        ? http.post(uri, headers: request.headers, body: request.bodyBytes)
        : http.get(uri);
  });
  try {
    for (var attempt = 0; attempt < 60; attempt++) {
      try {
        await http.get(local);
        break;
      } on http.ClientException {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
    final api = InviteApi(origin, client: client);
    const room = 'MR2,TM5,LF103#测试';
    final share = await api.publish(
      DuelInvite.buildLink(room, host: 'koishi.momobako.com', port: 7211),
    );
    final id = api.idOf(share)!;
    final page = await http.get(local.resolve(Uri.parse(share).path));
    if (!page.body.contains('/?invite=$id') || page.body.contains(room)) {
      throw StateError('landing page');
    }
    final link = await api.resolve(api.idOf('$origin/?invite=$id')!);
    final invite = DuelInvite.tryParse(link)!;
    if (invite.roomId != room ||
        invite.port != 7211 ||
        invite.host != 'koishi.momobako.com') {
      throw StateError('invalid room');
    }
    stdout.writeln('Flutter invite API → local Python service → H5 → room OK');
  } finally {
    client.close();
    process.kill();
    await process.exitCode;
    await dir.delete(recursive: true);
  }
}
