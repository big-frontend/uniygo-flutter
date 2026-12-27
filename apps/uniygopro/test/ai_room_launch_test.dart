import 'package:biz/widgets/ai/ai_bots.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniygopro/config/servers.dart';
import 'package:uniygopro/create_room/models/room_rule_config.dart';
import 'package:uniygopro/create_room/util/room_launch.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('加载 WindBot 目录：标识/标签唯一且带卡表', () async {
    final bots = await loadAiBots();
    expect(bots.length, 68);
    expect(bots.map((b) => b.deck).toSet().length, bots.length);
    expect(bots.map((b) => b.label).toSet().length, bots.length);
    final blueEyes = bots.firstWhere((b) => b.deck == 'Blue-Eyes');
    expect(blueEyes.main, isNotEmpty);
    expect(blueEyes.extra, isNotEmpty);
  });

  group('社区服 AI 房间：创建时不传卡组，进房后按 /ai 选择 AI', () {
    const longConfig = RoomRuleConfig(
      mode: 0,
      banlist: 0,
      hand: 6,
      draw: 2,
      noShuffle: true,
    );

    test('只生成普通房间串，不携带 AI 前缀', () {
      final password = buildRemoteAiLaunch(
        env: DuelEnvironment.mercury233,
        config: longConfig,
      );
      expect(password, contains('#'));
      expect(password.length, lessThanOrEqualTo(20));
      expect(password, isNot(startsWith('AI,')));
    });

    test('规则过长无法编码房间串时返回空串', () {
      final password = buildRemoteAiLaunch(
        env: DuelEnvironment.mercury233,
        config: const RoomRuleConfig(
          mode: 2,
          hand: 40,
          draw: 35,
          time: 999,
          noCheck: true,
          noShuffle: true,
        ),
      );
      expect(password, isEmpty);
    });
  });
}
