/// 自由房间的开房 / 进房动作（面板参数 + 圆盘一个动作）。
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:account_mycard/mycard_account_provider.dart';
import 'package:duelink/duelink.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:resource_data/env_config.dart';
import 'banlist_util.dart';
import 'room_rules.dart';

import 'package:account/account.dart' show requireMyCardAccount;
import '../../config/route.dart';
import '../../config/servers.dart';
import '../../util/snack_bar_util.dart';
import '../widgets/room_rule_panel.dart';

import 'package:biz/settings/ygo_settings_provider.dart';
import 'package:go_router/go_router.dart';
import '../models/room_rule_config.dart';

/// 6 位随机邀码：服务端不提供房间号时用于本地邀请展示。
String randomRoomCode() {
  final rnd = math.Random();
  return List.generate(6, (_) => rnd.nextInt(10)).join();
}

/// 1209 使用社区服的实时卡表序号。找不到时不能静默套用现行表。
RoomRuleConfig? classic1209Config(Iterable<int> hashes, int? hash) {
  if (hash == null) return null;
  final index = hashes.toList().indexOf(hash);
  return index < 0 ? null : RoomRuleConfig(mode: 0, master: 2, banlist: index);
}

/// 按所选环境建立房间，社区服使用完整房间串作为邀请凭证。
Future<void> createRoom(
  BuildContext context, {
  required DuelEnvironment env,
  required RoomRuleConfig config,
  bool use1209 = false,
}) async {
  if (kIsWeb && env == DuelEnvironment.mercury233) env = DuelEnvironment.koishi;

  if (env == DuelEnvironment.mercury233 || env == DuelEnvironment.koishi) {
    if (use1209) {
      final preset = classic1209Config(
        BanlistUtil.getTableMap().keys,
        BanlistUtil.getTableMap(type: EnvType.env1209).keys.singleOrNull,
      );
      if (preset == null) {
        showSnackBar(context, '未找到 2012.9.1 禁限卡表，无法创建 1209 房间');
        return;
      }
      config = preset;
    }
    // 社区服的进房凭证是「token#房间名」明文房间串：同串即同房，
    // 因此房间名必须随机，避免两间规则相同的房撞成同一间。
    final modeLabel = switch (config.mode) {
      0 => '单局',
      1 => 'BO3',
      _ => '2v2',
    };
    // 房间串总长上限 20：房间名用「6位随机-模式」。
    final String roomString;
    try {
      roomString = communityRoomPassword(
        env,
        config,
        // 随机部分放在最前，协议截短房间名时不会只剩相同的模式前缀。
        roomName: '${randomRoomCode()}-$modeLabel',
      );
    } on ArgumentError catch (error) {
      if (context.mounted) showSnackBar(context, '${error.message}');
      return;
    }
    // encodeRoomPassword 会自动截断房间名以满足 20 字符上限；
    // 返回空串说明 token 本身已占满上限，只能提示精简规则。
    if (roomString.isEmpty) {
      if (context.mounted) {
        showSnackBar(context, '当前规则选项过多，请精简后创建房间');
      }
      return;
    }
    // 以房间串里实际生效的名字为准（历史记录/展示与密码一致）。
    final hashIndex = roomString.indexOf('#');
    final effectiveName = hashIndex >= 0
        ? roomString.substring(hashIndex + 1)
        : roomString;
    final account = ProviderScope.containerOf(
      context,
      listen: false,
    ).read(myCardAccountProvider);
    final username = account?.username.isNotEmpty == true
        ? account?.username
        : "Guest";
    // 房间串就是进房凭证：邀码直接用它，好友复制后粘贴到「加入房间」即可。
    _enter(
      context,
      env,
      effectiveName,
      roomString,
      username,
      roomId: roomString,
    );
    return;
  }

  if (env.isClassic) {
    final account = ProviderScope.containerOf(
      context,
      listen: false,
    ).read(myCardAccountProvider);
    final username = account?.username.isNotEmpty == true
        ? account?.username
        : "Guest";
    final code = randomRoomCode();
    _enter(
      context,
      env,
      '${env.displayName}房间 $code',
      code,
      username,
      roomId: code,
    );
    return;
  }

  if (context.mounted) showSnackBar(context, '该环境暂不支持创建房间');
}

/// 加入房间：Koishi 直接用密码；MyCard 用房间号 + u16Secret 编码；233 用房间串。
Future<void> joinRoom(
  BuildContext context, {
  required DuelEnvironment env,
  String roomId = '',
  String password = '',
}) async {
  if (kIsWeb && env.schema == 'tcp') {
    showSnackBar(context, '此房间使用 TCP 服务器，请通过原生客户端加入');
    return;
  }
  var pass = password;
  String? username;

  if (env == DuelEnvironment.mycard) {
    final account = await requireMyCardAccount(
      context,
      reason: '加入 MyCard 私密房间',
    );
    if (account == null) return;
    if (!context.mounted) return;
    final u16 = await ProviderScope.containerOf(
      context,
      listen: false,
    ).read(myCardAccountProvider.notifier).fetchU16Secret();
    if (!context.mounted) return;
    username = account.username;
    pass = MyCardRoomPassword.encodeJoin(
      roomId: roomId,
      secret: u16,
      isPrivate: true,
    );
  }

  if (pass.isEmpty) {
    if (context.mounted) showSnackBar(context, '请填写房间密码');
    return;
  }
  _enter(
    context,
    env,
    '',
    pass,
    username,
    // MyCard 私密房用用户输入的房间号；公开房（含 408）随机生成一个用于邀请展示。
    roomId: roomId.isNotEmpty
        ? roomId
        : env.usesRoomStringDsl
        ? pass
        : randomRoomCode(),
  );
}

void _enter(
  BuildContext context,
  DuelEnvironment env,
  String roomName,
  String password,
  String? username, {
  String? roomId,
}) {
  if (!context.mounted) return;
  if (kIsWeb && env == DuelEnvironment.env1103) {
    unawaited(_openNexusRoom(context, password));
    return;
  }
  router.go(
    Routes.duelRoom,
    extra: <String, Object?>{
      'uri': env.connectionUri(),
      'serverPassword': password,
      'username': username,
      'roomName': roomName,
      'roomId': roomId,
    },
  );
}

/// 官网支持 room 链接。由玩家确认打开，不在 URL 中附带昵称或密码。
Uri nexusRoomLink(String room) => Uri.https('ocg1103nexus.com', '/', {
  'room': room.split(r'$').first,
  'autojoin': '0',
});

Future<void> _openNexusRoom(BuildContext context, String room) async {
  final url = nexusRoomLink(room);
  await showDialog<void>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: const Text('1103 环境 · Nexus'),
      content: SelectableText(
        '房间名 ${url.queryParameters['room']}\n在 Nexus 官网填写昵称后连接。请将房间名发给好友，房间密码需另行输入。',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () async {
            final opened = await launchUrl(url, webOnlyWindowName: '_blank');
            if (!dialog.mounted) return;
            if (opened) {
              Navigator.pop(dialog);
            } else {
              showSnackBar(dialog, '无法打开 Nexus，请允许浏览器打开新窗口');
            }
          },
          child: const Text('打开 Nexus 官网'),
        ),
      ],
    ),
  );
}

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

/// 233 AI 主机密码超过 15 字符时的普通房间名（短随机串，避免撞房）。
String _shortAiRoomName() {
  const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
  final rnd = math.Random();
  return List.generate(3, (_) => chars[rnd.nextInt(chars.length)]).join();
}

/// 社区服 AI 房间密码：普通房间串（空串表示房间密码生成失败）。
///
/// 不再使用建房时的 `AI,...` 主机密码（避免不同入口 AI 强度不一致及
/// 15 字符长度限制）；统一创建普通房间，进入等待室后自动发送 `/ai`
/// 召唤随机 AI，也可在等待室选择具体 WindBot 卡组替换。
String buildRemoteAiLaunch({
  required DuelEnvironment env,
  required RoomRuleConfig config,
}) {
  return communityRoomPassword(env, config, roomName: _shortAiRoomName());
}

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
  String password = '';
  try {
    if (useRemote) {
      password = buildRemoteAiLaunch(env: env, config: config);
    } else {
      // 本地 AI 同样不传 AI 主机密码；规则经 aiQueryOf 连接参数传给本地引擎。
      password = communityRoomPassword(
        env,
        config,
        roomName: _shortAiRoomName(),
      );
    }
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
      // 人机房间：等待室据此提供「添加 AI」（选择/查看卡组后发 /ai 让 AI 入座）。
      'aiRoom': true,
      'roomName': 'AI 人机对战',
      'roomId': 'AI 人机对战',
    },
  );
}
