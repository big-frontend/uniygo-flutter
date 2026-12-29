import 'package:biz/util/duel_invite.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniygopro/config/servers.dart';
import 'package:uniygopro/create_room/util/room_launch.dart';
import 'package:uniygopro/create_room/util/room_rules.dart';
import 'package:uniygopro/create_room/widgets/join_room_button.dart';

void main() {
  test('1209 通过卡表 hash 定位社区服序号，缺表时不创建默认房', () {
    expect(classic1209Config([1, 2], 1209), isNull);
    final config = classic1209Config([
      ...List.generate(102, (i) => i),
      1209,
    ], 1209)!;
    expect(
      communityRoomPassword(
        DuelEnvironment.koishi,
        config,
        roomName: '012345',
        lfTableIndex: config.banlist + 1,
      ),
      'MR2,TM5,LF103#012345',
    );
  });

  group('resolveJoinEnvironment', () {
    test('Koishi 房间串和带地址二维码优先使用 Koishi', () {
      const raw = DuelInvite(roomId: 'MR5#room');
      expect(
        resolveJoinEnvironment(raw, DuelEnvironment.koishi),
        DuelEnvironment.koishi,
      );
      expect(
        resolveJoinEnvironment(
          const DuelInvite(
            roomId: 'MR5#room',
            host: 'koishi.momobako.com',
            port: 7211,
          ),
          DuelEnvironment.mercury233,
        ),
        DuelEnvironment.koishi,
      );
      expect(
        resolveJoinEnvironment(
          raw,
          DuelEnvironment.mycard,
          community: DuelEnvironment.koishi,
        ),
        DuelEnvironment.koishi,
      );
    });

    test('Web 固定 Koishi，明确指向 233 的邀请不静默转到其他服务器', () {
      expect(
        resolveJoinEnvironment(
          const DuelInvite(roomId: 'MR5#room'),
          DuelEnvironment.mercury233,
          isWeb: true,
        ),
        DuelEnvironment.koishi,
      );
      expect(
        resolveJoinEnvironment(
          const DuelInvite(
            roomId: 'MR5#room',
            host: 's1.ygo233.com',
            port: 233,
          ),
          DuelEnvironment.koishi,
          isWeb: true,
        ),
        isNull,
      );
    });

    test('未知服务器地址不会回退进入另一间同名房', () {
      expect(
        resolveJoinEnvironment(
          const DuelInvite(
            roomId: 'MR5#room',
            host: 'unknown.test',
            port: 1234,
          ),
          DuelEnvironment.koishi,
        ),
        isNull,
      );
    });
    test('原生旧房间串未指定服务器时沿用 mercury233', () {
      final env = resolveJoinEnvironment(
        const DuelInvite(roomId: 'M,MR5#BO3-123456'),
        DuelEnvironment.env408,
        isWeb: false,
      );
      expect(env, DuelEnvironment.mercury233);
    });

    test('二维码带房主服务器时按 host/port 精确匹配', () {
      expect(
        resolveJoinEnvironment(
          const DuelInvite(
            roomId: '462890',
            host: 'tiramisu.moenext.com',
            port: 7912,
          ),
          DuelEnvironment.mercury233,
        ),
        DuelEnvironment.mycard,
      );
      expect(
        resolveJoinEnvironment(
          const DuelInvite(
            roomId: '123456',
            host: 'koishi.momobako.com',
            port: 1408,
          ),
          DuelEnvironment.koishi,
        ),
        DuelEnvironment.env408,
      );
    });

    test('没带服务器提示时退回当前页签环境', () {
      expect(
        resolveJoinEnvironment(
          const DuelInvite(roomId: '462890'),
          DuelEnvironment.env408,
        ),
        DuelEnvironment.env408,
      );
    });

    test('1103 原生 TCP 和 Web 网关对应同一环境，官网链接不含密码', () {
      const env = DuelEnvironment.env1103;
      final native = env.connectionUri(isWeb: false);
      expect(native.toString(), 'tcp://121.4.34.71:7911');
      final invite = DuelInvite(
        roomId: '012345',
        host: native.host,
        port: native.port,
      );
      expect(
        resolveJoinEnvironment(invite, DuelEnvironment.koishi, isWeb: true),
        env,
      );
      expect(env.connectionUri(isWeb: true).path, '/neos');
      expect(nexusRoomLink(r'M#012345$secret').queryParameters, {
        'room': 'M#012345',
        'autojoin': '0',
      });
    });

    test('1103 邀请和裸房号均保留 WSS 路径', () {
      const env = DuelEnvironment.env1103;
      final link = DuelInvite.buildLink(
        '012345',
        host: env.uri.host,
        port: env.uri.port,
      );
      final resolved = resolveJoinEnvironment(
        DuelInvite.tryParse(link)!,
        DuelEnvironment.env408,
        isWeb: true,
      );
      expect(resolved?.uri, Uri.parse('wss://ws.ocg1103nexus.com:443/neos'));
      expect(
        resolveJoinEnvironment(const DuelInvite(roomId: '012345'), env),
        env,
      );
    });

    test('当前环境无法用邀请码加入时返回 null', () {
      expect(
        resolveJoinEnvironment(
          const DuelInvite(roomId: '462890'),
          DuelEnvironment.ai,
        ),
        isNull,
      );
    });
  });
}
