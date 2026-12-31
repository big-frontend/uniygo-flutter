import 'dart:convert';
import 'package:biz/util/duel_invite.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:uniygopro/invite_api.dart';
import 'package:uniygopro/config/servers.dart';
import 'package:uniygopro/create_room/widgets/join_room_button.dart';

void main() {
  const origin = 'https://play.example.org';
  const id = 'AaBb12_3-4AaBb12_3-4zz';
  test('分享链接和网页入口只接受配置的 HTTPS 域名和合法 ID', () {
    final api = InviteApi(origin);
    expect(api.idOf('$origin/i/$id?from=wechat'), id);
    expect(api.idOf('$origin/?invite=$id'), id);
    for (final url in [
      'https://play.example.org.evil.test/i/$id',
      'http://play.example.org/i/$id',
      '$origin/i/a%2Fb123456',
      '$origin/i/$id/other',
      '$origin:444/i/$id',
    ]) {
      expect(api.idOf(url), isNull);
    }
  });

  test('分享与进房往返保留带 # 的原始房间凭证，短链不包含口令', () async {
    const room = 'MR2,TM5,LF103#012345';
    final env = DuelEnvironment.koishi;
    late String payload;
    final api = InviteApi(
      origin,
      client: MockClient((request) async {
        if (request.method == 'POST') {
          expect(request.url.toString(), '$origin/api/invites');
          payload = request.body;
          expect(jsonDecode(payload), {
            'room': room,
            'h': env.host,
            'p': env.port,
          });
          return http.Response(jsonEncode({'id': id}), 201);
        }
        expect(request.url.toString(), '$origin/api/invites/$id');
        return http.Response(payload, 200);
      }),
    );
    final url = await api.publish(
      DuelInvite.buildLink(room, host: env.host, port: env.port),
    );
    expect(url, '$origin/i/$id');
    final invite = DuelInvite.tryParse(await api.resolve(api.idOf(url)!))!;
    expect(invite.roomId, room);
    expect(resolveJoinEnvironment(invite, DuelEnvironment.env408), env);
  });

  test('过期和缺少服务器信息的邀请不能误入默认房间', () async {
    for (final code in [404, 410, 200]) {
      final api = InviteApi(
        origin,
        client: MockClient(
          (_) async => http.Response('{"room":"123456"}', code),
        ),
      );
      await expectLater(api.resolve(id), throwsA(isA<InviteError>()));
    }
  });
}
