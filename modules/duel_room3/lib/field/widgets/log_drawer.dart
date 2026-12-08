
import 'package:biz/duel/chat/duel_chat_provider.dart';
import 'package:biz/duel/field/duel_log_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../theme/hud_theme.dart';

/// 决斗日志 + 聊天抽屉（右侧滑入）。
class LogDrawer extends ConsumerStatefulWidget {
  const LogDrawer({super.key, required this.onClose});

  final VoidCallback onClose;

  @override
  ConsumerState<LogDrawer> createState() => _LogDrawerState();
}

class _LogDrawerState extends ConsumerState<LogDrawer> {
  final _input = TextEditingController();

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 战报独立成 duelLogProvider，只订阅 logs 这一个字段。
    final logs = ref.watch(duelLogProvider.select((s) => s.logs));
    final chat = ref.watch(duelChatProvider).messages;
    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            onTap: widget.onClose,
            child: const ColoredBox(color: Color(0x66000000)),
          ),
        ),
        Container(
          width: 320,
          color: HudTheme.bgDeep,
          padding: const EdgeInsets.all(12),
          child: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text('决斗日志', style: HudTheme.title),
                    const Spacer(),
                    InkWell(
                      onTap: widget.onClose,
                      child: const Icon(
                        Icons.close,
                        color: HudTheme.textSecondary,
                        size: 18,
                      ),
                    ),
                  ],
                ),
                const Divider(color: HudTheme.panelBorder),
                Expanded(
                  child: ListView(
                    reverse: true,
                    children: [
                      for (final log in logs.reversed)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Text(log, style: HudTheme.caption),
                        ),
                      if (chat.isNotEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 6),
                          child: Text('—— 聊天 ——', style: HudTheme.caption),
                        ),
                      for (final msg in chat.reversed)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Text(
                            '${msg.name}: ${msg.message}',
                            style: HudTheme.caption.copyWith(
                              color: HudTheme.cyan,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _input,
                        style: HudTheme.body,
                        decoration: const InputDecoration(
                          hintText: '发送聊天…',
                          hintStyle: HudTheme.caption,
                          isDense: true,
                          enabledBorder: UnderlineInputBorder(
                            borderSide: BorderSide(color: HudTheme.panelBorder),
                          ),
                        ),
                        onSubmitted: _send,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.send, size: 18),
                      color: HudTheme.cyan,
                      onPressed: () => _send(_input.text),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _send(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    ref.read(duelChatProvider.notifier).sendChat(trimmed);
    _input.clear();
  }
}
