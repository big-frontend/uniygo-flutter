import 'package:biz/settings/duel_server.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniygopro/config/servers.dart';
import 'package:uniygopro/create_room/util/room_rules.dart';
import 'package:uniygopro/create_room/models/room_rule_config.dart';

void main() {
  test('Web 强制 Koishi，原生按偏好选择', () {
    expect(
      communityEnvironment(DuelServerPreference.mercury233, isWeb: true),
      DuelEnvironment.koishi,
    );
    expect(
      communityEnvironment(DuelServerPreference.mercury233, isWeb: false),
      DuelEnvironment.mercury233,
    );
    expect(DuelEnvironment.koishi.canCreate, isTrue);
    expect(DuelEnvironment.koishi.usesRoomStringDsl, isTrue);
  });

  test('环境禁限标签与无禁限下标', () {
    expect(communityBanlistLabels(DuelEnvironment.koishi), ['服务器默认', '无禁限']);
    expect(communityNoBanlistIndex(DuelEnvironment.koishi), 1);
    expect(communityLfTableIndex(DuelEnvironment.koishi, 0), -1);
    expect(communityLfTableIndex(DuelEnvironment.koishi, 1), 0);
  });

  test('统一房间串：时间换算、默认时限与禁限映射', () {
    // Koishi 面板默认 180s，但服务器默认 240s，必须显式发送 TM3。
    expect(
      communityRoomPassword(
        DuelEnvironment.koishi,
        const RoomRuleConfig(),
        roomName: 'test',
      ),
      'TM3#test',
    );
    // Koishi 的「无禁限」统一走 banlist 下标 1 → NF。
    expect(
      communityRoomPassword(
        DuelEnvironment.koishi,
        const RoomRuleConfig(time: 60, banlist: 1),
        roomName: 'test',
      ),
      'TM1,NF#test',
    );
    // 233 的 60 秒同样转换为 TM1，不再被服务端当作 60 分钟。
    expect(
      communityRoomPassword(
        DuelEnvironment.mercury233,
        const RoomRuleConfig(time: 60),
        roomName: 'test',
        lfTableIndex: 4,
      ),
      'TM1,LF4#test',
    );
    // 233 默认 180s 与服务器默认一致，可省略 TM。
    expect(
      communityRoomPassword(
        DuelEnvironment.mercury233,
        const RoomRuleConfig(),
        roomName: 'test',
      ),
      'TM3#test',
    );
    // 双打选择 8000 LP 时显式携带 LP8000，避免服务端翻倍成 16000。
    expect(
      communityRoomPassword(
        DuelEnvironment.mercury233,
        const RoomRuleConfig(mode: 2),
        roomName: 'test',
      ),
      'T,TM3#test',
    );
  });

  test('RoomRuleConfig 只保留统一 banlist，并兼容旧 koishiNoBanlist', () {
    const config = RoomRuleConfig(time: 60, banlist: 1);
    final restored = RoomRuleConfig.fromJson(config.toJson());
    expect(restored.banlist, 1);
    expect(restored.time, 60);
    final legacy = RoomRuleConfig.fromJson({
      'env': 0,
      'banlist': 0,
      'koishiNoBanlist': true,
    });
    expect(legacy.banlist, 1);
    // 旧 Koishi 明确选过「服务器默认」时，不应沿用遗留的 233 banlist。
    final legacyDefault = RoomRuleConfig.fromJson({
      'env': 0,
      'banlist': 4,
      'koishiNoBanlist': false,
    });
    expect(legacyDefault.banlist, 0);
    // 新版 JSON 不含旧字段，按统一 banlist 读取。
    final current = RoomRuleConfig.fromJson({'env': 0, 'banlist': 1});
    expect(current.banlist, 1);
  });

  test('远端 AI 使用同一服务器映射，时间换算与房间串一致', () {
    expect(
      communityRoomPassword(
        DuelEnvironment.koishi,
        const RoomRuleConfig(mode: 1, time: 60),
        roomName: '',
        ai: true,
      ),
      'AI,M,TM1',
    );
    expect(
      communityRoomPassword(
        DuelEnvironment.mercury233,
        const RoomRuleConfig(mode: 1),
        roomName: '',
        ai: true,
      ),
      'AI,M,TM3',
    );
    expect(
      communityRoomPassword(
        DuelEnvironment.mercury233,
        const RoomRuleConfig(mode: 1, time: 60),
        roomName: '',
        ai: true,
      ),
      'AI,M,TM1',
    );
  });
}
