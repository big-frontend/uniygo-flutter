import 'package:biz/settings/duel_server.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniygopro/config/servers.dart';
import 'package:uniygopro/create_room/free/community_room_rules.dart';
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
  test('Koishi 参数不带 233 卡表序号，独立保留卡表选择', () {
    const config = RoomRuleConfig(time: 60, banlist: 3, koishiNoBanlist: true);
    expect(
      communityRoomPassword(
        DuelEnvironment.koishi,
        config,
        roomName: 'test',
        lfTableIndex: 4,
      ),
      'MR5,TM1,NF#test',
    );
    expect(
      communityRoomPassword(
        DuelEnvironment.mercury233,
        config,
        roomName: 'test',
        lfTableIndex: 4,
      ),
      'MR5,TM60,LF4#test',
    );
    final restored = RoomRuleConfig.fromJson(config.toJson());
    expect(restored.koishiNoBanlist, isTrue);
    expect(restored.banlist, 3);
  });
  test('远端 AI 使用同一服务器映射，原生 233 规则串保持原行为', () {
    expect(
      communityRoomPassword(
        DuelEnvironment.koishi,
        const RoomRuleConfig(mode: 1, time: 60),
        roomName: '',
        ai: true,
      ),
      'AI,M,MR5,TM1',
    );
    expect(
      communityRoomPassword(
        DuelEnvironment.mercury233,
        const RoomRuleConfig(mode: 1),
        roomName: '',
        ai: true,
      ),
      'AI,M,MR5',
    );
  });
}
