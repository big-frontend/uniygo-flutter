import 'package:account_mycard/mycard_account_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ygo_settings/theme/duel_theme.dart';

/// 账号个人信息弹窗（首页左侧玩家条点击打开）。
Future<void> showAccountProfileDialog(
  BuildContext context,
  MyCardAccount account,
) {
  return showDialog<void>(
    context: context,
    barrierColor: const Color(0x99000000),
    builder: (_) => AccountProfileDialog(account: account),
  );
}

class AccountProfileDialog extends ConsumerWidget {
  const AccountProfileDialog({super.key, required this.account});

  final MyCardAccount account;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = account.displayName.isNotEmpty ? account.displayName : '游客';
    final initial = name.characters.first;
    final email = account.email.trim().isEmpty ? '未绑定' : account.email.trim();
    return Dialog(
      key: const ValueKey('home-profile-dialog'),
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(16),
      child: Container(
        width: 360,
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
        decoration: BoxDecoration(
          color: DuelColors.panel,
          border: Border.all(color: DuelColors.borderPanel),
          borderRadius: BorderRadius.circular(4),
          boxShadow: const [
            BoxShadow(color: Color(0x88000000), blurRadius: 18),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.badge_outlined,
                  size: 16,
                  color: DuelColors.accent,
                ),
                const SizedBox(width: 8),
                Text(
                  '个人信息',
                  style: DuelType.sans(
                    12,
                    weight: FontWeight.w600,
                    color: DuelColors.textPrimary,
                  ),
                ),
                const Spacer(),
                IconButton(
                  key: const ValueKey('profile-dialog-close'),
                  tooltip: '关闭',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 28,
                    height: 28,
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(
                    Icons.close,
                    size: 15,
                    color: DuelColors.textMuted,
                  ),
                ),
              ],
            ),
            Container(height: 1, color: DuelColors.divider),
            const SizedBox(height: 14),
            Row(
              children: [
                Container(
                  width: 54,
                  height: 54,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xFF0A1420),
                    border: Border.all(color: DuelColors.accent),
                  ),
                  child: Text(
                    initial,
                    style: DuelType.serif(20, color: DuelColors.textPrimary),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: DuelType.sans(14, weight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '@${account.username}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: DuelType.sans(9.5, color: DuelColors.textMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _ProfileRow(label: '账号 ID', value: '#${account.id}'),
            _ProfileRow(label: '用户名', value: account.username),
            _ProfileRow(label: '显示名', value: name),
            _ProfileRow(label: '邮箱', value: email),
            _ProfileRow(label: '登录方式', value: 'MyCard'),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const ValueKey('profile-logout'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: DuelColors.textMuted,
                      side: const BorderSide(color: DuelColors.borderPanel),
                      shape: const RoundedRectangleBorder(),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      textStyle: DuelType.sans(9),
                    ),
                    onPressed: () {
                      ref.read(myCardAccountProvider.notifier).signOut();
                      Navigator.of(context).pop();
                    },
                    child: const Text('退出登录'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    key: const ValueKey('profile-ok'),
                    style: FilledButton.styleFrom(
                      backgroundColor: DuelColors.accent,
                      foregroundColor: DuelColors.inkOnAccent,
                      shape: const RoundedRectangleBorder(),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      textStyle: DuelType.sans(9),
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('关闭'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileRow extends StatelessWidget {
  const _ProfileRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 68,
          child: Text(
            label,
            style: DuelType.sans(9, color: DuelColors.textMuted),
          ),
        ),
        Expanded(
          child: Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: DuelType.sans(9, color: DuelColors.textBody),
          ),
        ),
      ],
    ),
  );
}
