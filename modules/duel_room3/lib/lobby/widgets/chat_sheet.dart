/// 等待室聊天抽屉。
library;

import 'package:biz/duel/states/duel_chat_state.dart';
import 'package:flutter/material.dart';

import '../../theme/hud_theme.dart';
import '../../theme/duel_style.dart';

/// 房间聊天抽屉（纯展示组件）。
///
/// 消息列表与发送动作全部由调用方注入：等待室底栏经 `showRoomChat`
/// （lobby/room_chat_launcher.dart）把房间级容器桥接给弹层后传入，
/// 本组件不 import riverpod、不持有任何 provider 订阅。
class ChatSheet extends StatefulWidget {
  const ChatSheet({
    super.key,
    required this.messages,
    required this.onSendChat,
  });

  /// 聊天消息（最新在后）。
  final List<ChatMessage> messages;

  /// 发送聊天；空串由本组件过滤掉。
  final ValueChanged<String> onSendChat;

  @override
  State<ChatSheet> createState() => ChatSheetState();
}

class ChatSheetState extends State<ChatSheet> {
  final _input = TextEditingController();

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final messages = widget.messages;
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    return LayoutBuilder(
      builder: (context, box) {
        final available = box.maxHeight - insets;
        final compact = available < 180;
        final margin = compact ? 4.0 : 12.0;
        final height = (available - margin * 2).clamp(0.0, 360.0);
        return Padding(
          padding: EdgeInsets.only(bottom: insets),
          child: Container(
            key: const ValueKey('chat-sheet-panel'),
            height: height,
            margin: EdgeInsets.all(margin),
            padding: EdgeInsets.symmetric(
              horizontal: 14,
              vertical: compact ? 4 : 14,
            ),
            decoration: BoxDecoration(
              color: duelPanel,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: duelLine),
            ),
            child: Column(
              children: [
                if (!compact) ...[
                  const Text('聊天', style: HudTheme.title),
                  const Divider(color: duelLine),
                ],
                Expanded(
                  child: ListView(
                    reverse: true,
                    children: [
                      for (final msg in messages.reversed)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Text(
                            '${msg.name}: ${msg.message}',
                            style: HudTheme.body,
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
                          hintText: '发送消息…',
                          hintStyle: HudTheme.caption,
                          isDense: true,
                        ),
                        onSubmitted: _send,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.send, size: 18),
                      color: duelCyan,
                      onPressed: () => _send(_input.text),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _send(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    widget.onSendChat(trimmed);
    _input.clear();
  }
}
