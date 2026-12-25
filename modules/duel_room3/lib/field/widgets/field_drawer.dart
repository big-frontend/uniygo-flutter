import 'package:biz/duel/chat/duel_chat_provider.dart';
import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/duel/field/duel_log_provider.dart';
import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/widgets/duel_tools/duel_chat_drawer.dart';
import 'package:biz/widgets/duel_tools/duel_log_drawer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/hud_theme.dart';
import '../field_interaction.dart';

class FieldDrawer extends ConsumerWidget {
  const FieldDrawer({
    super.key,
    required this.panel,
    required this.input,
    required this.draft,
  });
  final FieldPanel panel;
  final FieldInteraction input;
  final TextEditingController draft;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chat = panel == FieldPanel.chat;
    return Material(
      color: HudTheme.panelBg,
      shape: const Border(
        left: BorderSide(color: HudTheme.panelBorder, width: 2),
      ),
      textStyle: HudTheme.body,
      child: LayoutBuilder(
        builder: (context, box) => Column(
          children: [
            if (box.maxHeight >= 135)
              Row(
                children: [
                  const SizedBox(width: 12),
                  Icon(
                    chat ? Icons.forum_outlined : Icons.history_edu,
                    color: HudTheme.gold,
                    size: 19,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(chat ? '房间聊天' : '决斗日志', style: HudTheme.title),
                  ),
                  IconButton(
                    tooltip: chat ? '切换到日志' : '切换到聊天',
                    onPressed: () => input.showPanel(
                      chat ? FieldPanel.log : FieldPanel.chat,
                    ),
                    icon: Icon(
                      chat ? Icons.history_edu : Icons.forum_outlined,
                      color: HudTheme.cyan,
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭侧栏',
                    onPressed: () => input.showPanel(FieldPanel.closed),
                    icon: const Icon(Icons.close, color: HudTheme.textPrimary),
                  ),
                ],
              ),
            const Divider(height: 1, color: HudTheme.panelBorder),
            Expanded(
              child: chat
                  ? DuelChatDrawer(
                      messages: ref.watch(duelChatProvider).messages,
                      draft: draft,
                      onSend: ref.read(duelChatProvider.notifier).sendChat,
                    )
                  : DuelLogDrawer(
                      entries: ref.watch(
                        duelLogProvider.select((s) => s.entries),
                      ),
                      duelist: ref.watch(
                        duelRoomProvider.select((s) => s.selfType.isDuelist),
                      ),
                      myController: ref.watch(
                        duelBoardProvider.select((s) => s.myController),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
