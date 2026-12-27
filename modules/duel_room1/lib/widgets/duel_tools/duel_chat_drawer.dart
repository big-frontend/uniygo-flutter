import 'package:biz/duel/states/duel_chat_state.dart';
import 'package:flutter/material.dart';
import 'tools_theme.dart';

class DuelChatDrawer extends StatelessWidget {
  const DuelChatDrawer({
    super.key,
    required this.messages,
    required this.draft,
    required this.onSend,
  });
  final List<ChatMessage> messages;
  final TextEditingController draft;
  final ValueChanged<String> onSend;
  void send() {
    final text = draft.text.trim();
    if (text.isEmpty) return;
    onSend(text);
    draft.clear();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Expanded(
        child: messages.isEmpty
            ? const Center(child: Text('还没有聊天消息'))
            : ListView.builder(
                reverse: true,
                padding: const EdgeInsets.all(14),
                itemCount: messages.length,
                itemBuilder: (context, i) {
                  final m = messages[messages.length - 1 - i];
                  final color = m.playerIndex == kSystemChatPlayer
                      ? ToolsTheme.gold
                      : m.playerIndex.isEven
                      ? ToolsTheme.aqua
                      : ToolsTheme.rose;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                m.name,
                                style: TextStyle(
                                  color: color,
                                  fontWeight: FontWeight.bold,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Text(
                              TimeOfDay.fromDateTime(m.time).format(context),
                              style: const TextStyle(
                                fontSize: 11,
                                color: ToolsTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          m.message,
                          style: const TextStyle(color: ToolsTheme.ivory),
                        ),
                      ],
                    ),
                  );
                },
              ),
      ),
      Padding(
        padding: const EdgeInsets.all(10),
        child: TextField(
          controller: draft,
          style: const TextStyle(color: ToolsTheme.ivory),
          onSubmitted: (_) => send(),
          textInputAction: TextInputAction.send,
          decoration: InputDecoration(
            hintText: '发送聊天…',
            hintStyle: const TextStyle(color: ToolsTheme.textSecondary),
            suffixIcon: IconButton(
              tooltip: '发送',
              icon: const Icon(Icons.send_rounded, color: ToolsTheme.gold),
              onPressed: send,
            ),
          ),
        ),
      ),
    ],
  );
}
