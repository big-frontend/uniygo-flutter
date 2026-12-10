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
    // 软键盘弹起时整条抽屉贴着键盘顶部：让出 insets，并把高度收进键盘上方
    // 的剩余空间（应用在 app.dart 里已把真实键盘高度换算成设计坐标）。
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    final available = MediaQuery.sizeOf(context).height - insets - 24;
    final height = available < 180
        ? 180.0
        : (available > 360 ? 360.0 : available);
    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: Container(
        key: const ValueKey('chat-sheet-panel'),
        height: height,
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: duelPanel,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: duelLine),
        ),
        child: Column(
          children: [
            const Text('聊天', style: HudTheme.title),
            const Divider(color: duelLine),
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
  }

  void _send(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    widget.onSendChat(trimmed);
    _input.clear();
  }
}
