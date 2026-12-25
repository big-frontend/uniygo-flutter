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
    builder: (ctx) {
      final media = MediaQuery.of(ctx);
      // Dialog 默认上下各 40 inset；矮屏（手机横屏）下收窄二维码与间距，
      // 并用 SingleChildScrollView 兜底，避免 Column 垂直溢出。
      final available = media.size.height - media.padding.vertical - 80;
      final compact = available < 420;
      final qrSize = compact ? 108.0 : 156.0;
      final longRoomId = roomId.length > 12;
      return Dialog(
        key: const ValueKey('invite-dialog'),
        backgroundColor: DuelTheme.panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: DuelTheme.panelBorder),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              compact ? 16 : 20,
              compact ? 10 : 12,
              compact ? 16 : 20,
              compact ? 12 : 20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.person_add_alt_1_rounded,
                      color: DuelTheme.accent,
                      size: compact ? 18 : 20,
                    ),
                    SizedBox(width: compact ? 6 : 8),
                    Text(
                      '邀请好友',
                      style: TextStyle(
                        color: DuelTheme.textPrimary,
                        fontSize: compact ? 15 : 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      key: const ValueKey('invite-close'),
                      tooltip: '关闭',
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: Icon(
                        Icons.close_rounded,
                        size: compact ? 18 : 18,
                        color: DuelTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: compact ? 2 : 4),
                Text(
                  roomId,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: DuelTheme.accent,
                    fontSize: compact
                        ? (longRoomId ? 12 : 22)
                        : (longRoomId ? 13 : 26),
                    fontWeight: FontWeight.w800,
                    letterSpacing: longRoomId ? 0 : (compact ? 4 : 5),
                  ),
                ),
                SizedBox(height: compact ? 6 : 12),
                Container(
                  padding: EdgeInsets.all(compact ? 8 : 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: QrCodeView(
                    data: link,
                    size: qrSize,
                    backgroundColor: Colors.white,
                  ),
                ),
                SizedBox(height: compact ? 6 : 10),
                Text(
                  '扫描二维码或复制链接发给好友',
                  style: TextStyle(
                    color: DuelTheme.textSecondary,
                    fontSize: compact ? 11 : 12,
                  ),
                ),
                SizedBox(height: compact ? 4 : 6),
                SelectableText(
                  link,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: DuelTheme.accent,
                    fontSize: 10,
                  ),
                ),
                SizedBox(height: compact ? 8 : 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        key: const ValueKey('invite-copy-room'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: DuelTheme.textBody,
                          side: const BorderSide(
                            color: DuelTheme.panelBorder,
                          ),
                          minimumSize: const Size(0, 44),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          textStyle: TextStyle(
                            fontSize: compact ? 13 : 14,
                          ),
                        ),
                        onPressed: () => copy(roomId, '房间号已复制'),
                        child: const Text('复制房间号'),
                      ),
                    ),
                    SizedBox(width: compact ? 8 : 10),
                    Expanded(
                      child: FilledButton(
                        key: const ValueKey('invite-copy-link'),
                        style: FilledButton.styleFrom(
                          backgroundColor: DuelTheme.accent,
                          foregroundColor: DuelTheme.background,
                          minimumSize: const Size(0, 44),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          textStyle: TextStyle(
                            fontSize: compact ? 13 : 14,
                          ),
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
      );
    },
  );
}
