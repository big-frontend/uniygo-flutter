import 'package:biz/util/duel_invite.dart';
import 'package:biz/widgets/qr_code_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/duel_theme.dart';

/// 等候室「邀请好友」弹层：房间号 + 二维码 + 分享链接。
Future<void> showInviteFriendDialog(
  BuildContext context,
  String roomId, {
  String? host,
  int? port,
}) {
  final link = DuelInvite.buildLink(roomId, host: host, port: port);

  void copy(String text, String toast) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(toast)));
  }

  return showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      key: const ValueKey('invite-dialog'),
      backgroundColor: DuelTheme.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: DuelTheme.panelBorder),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.person_add_alt_1_rounded,
                    color: DuelTheme.accent,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    '邀请好友',
                    style: TextStyle(
                      color: DuelTheme.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    key: const ValueKey('invite-close'),
                    tooltip: '关闭',
                    onPressed: () => Navigator.of(ctx).pop(),
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: DuelTheme.textSecondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                roomId,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: DuelTheme.accent,
                  fontSize: roomId.length > 12 ? 13 : 26,
                  fontWeight: FontWeight.w800,
                  letterSpacing: roomId.length > 12 ? 0 : 5,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: QrCodeView(
                  data: link,
                  size: 156,
                  backgroundColor: Colors.white,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                '扫描二维码或复制链接发给好友',
                style: TextStyle(color: DuelTheme.textSecondary, fontSize: 12),
              ),
              const SizedBox(height: 6),
              SelectableText(
                link,
                textAlign: TextAlign.center,
                style: const TextStyle(color: DuelTheme.accent, fontSize: 10),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const ValueKey('invite-copy-room'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: DuelTheme.textBody,
                        side: const BorderSide(color: DuelTheme.panelBorder),
                      ),
                      onPressed: () => copy(roomId, '房间号已复制'),
                      child: const Text('复制房间号'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      key: const ValueKey('invite-copy-link'),
                      style: FilledButton.styleFrom(
                        backgroundColor: DuelTheme.accent,
                        foregroundColor: DuelTheme.background,
                      ),
                      onPressed: () => copy(link, '分享链接已复制'),
                      child: const Text('复制分享链接'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
