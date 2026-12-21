/// 人机对决：按规则面板生成 AI 对局参数并直接开局。
library;

import 'package:account_mycard/mycard_account_provider.dart';
import 'package:biz/route.dart';
import 'package:biz/settings/ygo_settings_provider.dart';
import 'package:duelink/duelink.dart' show Room233Password;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../../config/route.dart';
import '../../util/snack_bar_util.dart';
import '../free/community_room_rules.dart';
import '../../config/servers.dart';
import '../util/banlist_util.dart';
import '../models/room_rule_config.dart';

/// 本地 AI 引擎的连接查询参数（规则经 URI 传给本地引擎）。
Map<String, String> aiQueryOf(RoomRuleConfig config, {int agent = 0}) => {
  'lp': config.startLpValue.toString(),
  'hand': config.startHandValue.toString(),
  'draw': config.drawCountValue.toString(),
  'rule': config.rule.toString(),
  'mode': config.mode.toString(),
  'mr': config.duelRuleValue.toString(),
  'nc': config.noCheck ? '1' : '0',
  'ns': config.noShuffle ? '1' : '0',
  'tl': config.timeLimitValue.toString(),
  'agent': agent.toString(),
};

/// 人机对决：按设置页的 AI 偏好开局（本地引擎 / 所选社区服 AI）。
Future<void> startAiDuel(BuildContext context, RoomRuleConfig config) async {
  final container = ProviderScope.containerOf(context, listen: false);
  await container.read(ygoSettingsProvider.notifier).ensureLoaded();
  if (!context.mounted) return;
  final settings = container.read(ygoSettingsProvider);
  final useRemote = settings.aiServer233;
  final ai = settings.aiSettings;
  // 远端 AI 的推理模型由服务端决定，agent 固定 -1。
  final agent = useRemote ? -1 : ai.agent;
  final env = useRemote
      ? communityEnvironment(settings.duelServer)
      : DuelEnvironment.ai;
  final base = Uri.tryParse('${env.schema}://${env.host}:${env.port}');
  final account = container.read(myCardAccountProvider);
  final username = account?.username.isNotEmpty == true
      ? account?.username
      : "Guest";
  final String password;
  try {
    password = useRemote
        ? communityRoomPassword(
            env,
            config,
            roomName: '',
            ai: true,
            lfTableIndex: env == DuelEnvironment.mercury233
                ? BanlistUtil.mercury233IndexAt(config.banlist)
                : -1,
          )
        : Room233Password.encodeAiHostPassword(
            mode: config.mode,
            duelRule: config.duelRuleValue,
            rule: config.rule,
            timeLimit: config.timeLimitValue,
            startLp: config.startLpValue,
            startHand: config.startHandValue,
            drawCount: config.drawCountValue,
            noCheckDeck: config.noCheck,
            noShuffleDeck: config.noShuffle,
            lfTableIndex: BanlistUtil.mercury233IndexAt(config.banlist),
          );
  } on ArgumentError catch (error) {
    if (context.mounted) showSnackBar(context, '${error.message}');
    return;
  }
  if (password.isEmpty) {
    if (context.mounted) showSnackBar(context, '当前规则选项过多，请精简后创建人机房间');
    return;
  }
  context.go(
    Routes.duelRoom,
    extra: <String, Object?>{
      'uri': base?.replace(queryParameters: aiQueryOf(config, agent: agent)),
      'serverPassword': password,
      'username': username,
      // 人机房间：等待室底栏据此提供「呼叫 AI」（发 /ai 让 AI 入座）。
      'aiRoom': true,
      'roomName': 'AI 人机对战',
      'roomId': 'AI 人机对战',
    },
  );
}
