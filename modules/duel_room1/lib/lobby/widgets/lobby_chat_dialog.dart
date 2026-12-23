import 'package:biz/duel/chat/duel_chat_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/duel_theme.dart';

/// 打开等候室房间聊天（桥接房间级 ProviderScope 给弹层）。
Future<void> showLobbyChat(BuildContext context) {
  final container = ProviderScope.containerOf(context);
  return showDialog<void>(
    context: context,
    builder: (_) => UncontrolledProviderScope(
      container: container,
      child: const _LobbyChatDialog(),
    ),
  );
}

class _LobbyChatDialog extends ConsumerStatefulWidget {
  const _LobbyChatDialog();

  @override
  ConsumerState<_LobbyChatDialog> createState() => _LobbyChatDialogState();
}

class _LobbyChatDialogState extends ConsumerState<_LobbyChatDialog> {
  final _input = TextEditingController();

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _send() {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    ref.read(duelChatProvider.notifier).sendChat(text);
    _input.clear();
  }

  @override
  Widget build(BuildContext context) {
    final messages = ref.watch(duelChatProvider).messages;
    return Dialog(
      key: const ValueKey('lobby-chat-dialog'),
      backgroundColor: DuelTheme.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: DuelTheme.panelBorder),
      ),
      child: SizedBox(
        width: 420,
        height: 360,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 4, 4),
              child: Row(
                children: [
                  const Icon(
                    Icons.chat_bubble_outline,
                    color: DuelTheme.accent,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    '房间聊天',
                    style: TextStyle(
                      color: DuelTheme.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    key: const ValueKey('lobby-chat-close'),
                    tooltip: '关闭',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: DuelTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(color: DuelTheme.panelBorder, height: 1),
            Expanded(
              child: messages.isEmpty
                  ? const Center(
                      child: Text(
                        '还没有聊天消息',
                        style: TextStyle(
                          color: DuelTheme.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    )
                  : ListView.builder(
                      reverse: true,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      itemCount: messages.length,
                      itemBuilder: (context, index) {
                        final msg = messages[messages.length - 1 - index];
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: '${msg.name}: ',
                                  style: const TextStyle(
                                    color: DuelTheme.accent,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                TextSpan(text: msg.message),
                              ],
                            ),
                            style: const TextStyle(
                              color: DuelTheme.textBody,
                              fontSize: 13,
                            ),
                          ),
                        );
                      },
                    ),
            ),
            const Divider(color: DuelTheme.panelBorder, height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 4, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('lobby-chat-input'),
                      controller: _input,
                      style: const TextStyle(
                        color: DuelTheme.textPrimary,
                        fontSize: 13,
                      ),
                      decoration: const InputDecoration(
                        hintText: '发送消息…',
                        hintStyle: TextStyle(
                          color: DuelTheme.textSecondary,
                          fontSize: 13,
                        ),
                        border: InputBorder.none,
                        isDense: true,
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('lobby-chat-send'),
                    tooltip: '发送',
                    onPressed: _send,
                    icon: const Icon(
                      Icons.send_rounded,
                      size: 18,
                      color: DuelTheme.accent,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
