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

/// 人机对决：按设置页的 AI 偏好开局（本地引擎 / 233 服 AI）。
Future<void> startAiDuel(BuildContext context, RoomRuleConfig config) async {
  final container = ProviderScope.containerOf(context, listen: false);
  await container.read(ygoSettingsProvider.notifier).ensureLoaded();
  if (!context.mounted) return;
  final settings = container.read(ygoSettingsProvider);
  final useServer233 = settings.aiServer233;
  final ai = settings.aiSettings;
  // 233 服 AI 的推理模型由服务端决定，agent 固定 -1。
  final agent = useServer233 ? -1 : ai.agent;
  final env = useServer233 ? DuelEnvironment.mercury233 : DuelEnvironment.ai;
  final base = Uri.tryParse('${env.schema}://${env.host}:${env.port}');
  final account = container.read(myCardAccountProvider);
  final username = account?.username.isNotEmpty == true
      ? account?.username
      : "Guest";
  context.go(
    Routes.duelRoom,
    extra: <String, Object?>{
      'uri': base?.replace(queryParameters: aiQueryOf(config, agent: agent)),
      'serverPassword': Room233Password.encodeAiHostPassword(
        // 233 卡表序号（>0 → LFn，0 → NF，-1 → 不写）。
        lfTableIndex: BanlistUtil.mercury233IndexAt(config.banlist),
        mode: config.mode, // 0=单局 / 1=三局两胜 / 2=双打
        duelRule: config.duelRuleValue,
        rule: config.rule,
        timeLimit: config.timeLimitValue,
        startLp: config.startLpValue,
        startHand: config.startHandValue,
        drawCount: config.drawCountValue,
        noCheckDeck: config.noCheck,
        noShuffleDeck: config.noShuffle,
      ),
      'username': username,
      // 人机房间：等待室底栏据此提供「呼叫 AI」（发 /ai 让 AI 入座）。
      'aiRoom': true,
      'roomName': 'AI 人机对战',
      'roomId': 'AI 人机对战',
    },
  );
}
