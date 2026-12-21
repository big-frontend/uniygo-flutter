/// 自由房间的开房 / 进房动作（面板参数 + 圆盘一个动作）。
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:account_mycard/mycard_account_provider.dart';
import 'package:biz/route.dart';
import 'package:duelink/duelink.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'community_room_rules.dart';

import 'package:account/account.dart' show requireMyCardAccount;
import '../../config/route.dart';
import '../../config/servers.dart';
import '../../util/snack_bar_util.dart';
import '../util/banlist_util.dart';
import '../widgets/room_rule_panel.dart';

/// 6 位随机邀码：服务端不提供房间号时用于本地邀请展示。
String randomRoomCode() {
  final rnd = math.Random();
  return List.generate(6, (_) => rnd.nextInt(10)).join();
}

/// 按所选环境建立房间，社区服使用完整房间串作为邀请凭证。
Future<void> createFreeRoom(
  BuildContext context, {
  required DuelEnvironment env,
  required RoomRuleConfig config,
}) async {
  if (kIsWeb && env == DuelEnvironment.mercury233) env = DuelEnvironment.koishi;
  if (env == DuelEnvironment.mycard) {
    final account = await requireMyCardAccount(
      context,
      reason: '创建 MyCard 私密房间',
    );
    if (account == null) return;
    if (!context.mounted) return;
    final u16 = await ProviderScope.containerOf(
      context,
      listen: false,
    ).read(myCardAccountProvider.notifier).fetchU16Secret();
    if (!context.mounted) return;
    final externalId = account.externalId != 0
        ? account.externalId
        : account.id;
    final roomId = '${MyCardRoomPassword.derivePrivateRoomId(externalId)}';
    final roomName = 'MyCard 私密房 $roomId';
    final password = MyCardRoomPassword.encodeCreate(
      mode: config.mode, // 0=单局 / 1=三局两胜 / 2=双打
      duelRule: config.duelRuleValue,
      rule: config.rule,
      noCheckDeck: config.noCheck,
      noShuffleDeck: config.noShuffle,
      autoDeath: config.autoDeath,
      startLp: config.startLpValue,
      startHand: config.startHandValue,
      drawCount: config.drawCountValue,
      roomId: roomId,
      secret: u16,
      isPrivate: true,
    );
    _enter(context, env, roomName, password, account.username, roomId: roomId);
    return;
  }

  if (env == DuelEnvironment.mercury233 || env == DuelEnvironment.koishi) {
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
        lfTableIndex: env == DuelEnvironment.mercury233
            ? BanlistUtil.mercury233IndexAt(config.banlist)
            : -1,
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

  if (env == DuelEnvironment.env408) {
    final account = ProviderScope.containerOf(
      context,
      listen: false,
    ).read(myCardAccountProvider);
    final username = account?.username.isNotEmpty == true
        ? account?.username
        : "Guest";
    final code = randomRoomCode();
    _enter(context, env, '408 房间 $code', code, username, roomId: code);
    return;
  }

  if (context.mounted) showSnackBar(context, '该环境暂不支持创建房间');
}

/// 加入房间：Koishi 直接用密码；MyCard 用房间号 + u16Secret 编码；233 用房间串。
Future<void> joinFreeRoom(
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
  router.go(
    Routes.duelRoom,
    extra: <String, Object?>{
      'uri': Uri.tryParse('${env.schema}://${env.host}:${env.port}'),
      'serverPassword': password,
      'username': username,
      'roomName': roomName,
      'roomId': roomId,
    },
  );
}
