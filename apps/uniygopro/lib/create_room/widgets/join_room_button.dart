/// 加入好友房间：扫码（移动端）/ 粘贴邀请码（桌面、Web）后进房。
library;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:biz/settings/ygo_settings_provider.dart';

import 'package:biz/util/duel_invite.dart';
import 'package:duel_room3/util/invite/qr_scan_dialog.dart';
import 'package:ygo_settings/theme/duel_controls.dart';
import 'package:ygo_settings/theme/duel_sound.dart';
import 'package:ygo_settings/theme/duel_theme.dart';

import '../../config/servers.dart';
import '../../invite_api.dart';
import '../../util/snack_bar_util.dart';
import '../util/room_launch.dart';

/// 邀请里的服务器地址优先；裸房间串跟随当前社区服务器设置。
DuelEnvironment? resolveJoinEnvironment(
  DuelInvite invite,
  DuelEnvironment fallback, {
  DuelEnvironment community = DuelEnvironment.mercury233,
  bool isWeb = kIsWeb,
}) {
  if (invite.hasServerHint) {
    final nexus = DuelEnvironment.nexusTcp;
    if (invite.host == nexus.host && invite.port == nexus.port) {
      return DuelEnvironment.env1103;
    }
    for (final env in DuelEnvironment.values) {
      if (env.host == invite.host && env.port == invite.port) {
        return isWeb && env.schema == 'tcp' ? null : env;
      }
    }
    return null;
  }
  if (isWeb && community.schema == 'tcp') community = DuelEnvironment.koishi;
  if (isWeb && fallback.schema == 'tcp') fallback = DuelEnvironment.koishi;
  if (fallback == DuelEnvironment.env1103) return fallback;
  if (invite.roomId.contains('#')) {
    return fallback.usesRoomStringDsl ? fallback : community;
  }
  return switch (fallback) {
    DuelEnvironment.koishi ||
    DuelEnvironment.mycard ||
    DuelEnvironment.mercury233 ||
    DuelEnvironment.env408 => fallback,
    _ => null,
  };
}

/// 解析邀请文本并进房；[fallback] 为当前页签选中的环境。
Future<void> joinRoomByInviteText(
  BuildContext context,
  String raw, {
  required DuelEnvironment fallback,
}) async {
  final api = InviteApi.instance;
  final id = api.idOf(raw);
  if (id != null) {
    try {
      raw = await api.resolve(id);
    } on InviteError catch (error) {
      if (context.mounted) showSnackBar(context, error.message);
      return;
    }
    if (!context.mounted) return;
  }
  final invite = DuelInvite.tryParse(raw);
  if (invite == null) {
    showSnackBar(context, '邀请码无法识别');
    return;
  }
  final container = ProviderScope.containerOf(context, listen: false);
  await container.read(ygoSettingsProvider.notifier).ensureLoaded();
  if (!context.mounted) return;
  final community = communityEnvironment(
    container.read(ygoSettingsProvider).duelServer,
  );
  final nexusLink = Uri.tryParse(raw.trim())?.host == 'ocg1103nexus.com';
  final effectiveFallback = nexusLink
      ? DuelEnvironment.env1103
      : fallback.usesRoomStringDsl
      ? community
      : fallback;
  final env = resolveJoinEnvironment(
    invite,
    effectiveFallback,
    community: community,
  );
  if (env == null) {
    showSnackBar(context, kIsWeb ? '此邀请的服务器不支持浏览器连接，请使用原生客户端' : '邀请码中的服务器暂不支持');
    return;
  }
  // MyCard 用房间 ID + u16Secret 现场编码；233/408 的房间串与邀码本身即密码。
  final password = env.useEncodedPassword ? '' : invite.roomId;
  await joinRoom(context, env: env, roomId: invite.roomId, password: password);
}

/// 「加入房间」按钮：扫码 / 粘贴邀请码后直接进房。
class JoinRoomButton extends StatelessWidget {
  const JoinRoomButton({super.key, required this.fallbackEnv});

  /// 当前页签选中的环境（邀请信息没带服务器提示时用它）。
  final DuelEnvironment fallbackEnv;

  Future<void> _onTap(BuildContext context) async {
    DuelSounds.dialogOpen();
    final raw = await showRoomQrScanDialog(context);
    if (raw == null || !context.mounted) return;
    await joinRoomByInviteText(context, raw, fallback: fallbackEnv);
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      right: 10,
      top: 8,
      width: 80,
      height: 30,
      child: DuelHit(
        key: const ValueKey('create-room-join'),
        onTap: () => _onTap(context),
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFF0A121C),
            border: Border.all(color: DuelColors.border),
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.qr_code_scanner,
                size: 13,
                color: DuelColors.accent,
              ),
              const SizedBox(width: 6),
              Text('加入房间', style: DuelType.sans(9, color: DuelColors.textBody)),
            ],
          ),
        ),
      ),
    );
  }
}
