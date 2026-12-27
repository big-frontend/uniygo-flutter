import 'package:biz/duel/states/duel_chat_state.dart';
import 'package:biz/duel/states/duel_log_state.dart';
import 'package:biz/widgets/card_image.dart';
import 'package:biz/duel/chat/duel_chat_provider.dart';
import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/duel/field/duel_log_provider.dart';
import 'package:biz/duel/room/duel_room_provider.dart';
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
                  ? _ChatStream(
                      messages: ref.watch(duelChatProvider).messages,
                      draft: draft,
                      onSend: ref.read(duelChatProvider.notifier).sendChat,
                    )
                  : _DuelTimeline(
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

class _ChatStream extends StatelessWidget {
  const _ChatStream({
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
            ? const Center(child: Text('暂无聊天消息'))
            : ListView.builder(
                reverse: true,
                padding: const EdgeInsets.all(12),
                itemCount: messages.length,
                itemBuilder: (context, i) {
                  final m = messages[messages.length - 1 - i];
                  final system = m.playerIndex == kSystemChatPlayer;
                  final tint = system
                      ? HudTheme.gold
                      : m.playerIndex.isEven
                      ? HudTheme.cyan
                      : HudTheme.danger;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: tint.withValues(alpha: .07),
                      border: Border(left: BorderSide(color: tint, width: 2)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                m.name,
                                style: HudTheme.body.copyWith(color: tint),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Text(
                              TimeOfDay.fromDateTime(m.time).format(context),
                              style: HudTheme.caption,
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(m.message, style: HudTheme.body),
                      ],
                    ),
                  );
                },
              ),
      ),
      Padding(
        padding: const EdgeInsets.all(8),
        child: TextField(
          controller: draft,
          style: HudTheme.body,
          textInputAction: TextInputAction.send,
          onSubmitted: (_) => send(),
          decoration: InputDecoration(
            filled: true,
            fillColor: HudTheme.bgDeep,
            hintText: '发送聊天…',
            hintStyle: HudTheme.caption,
            enabledBorder: const OutlineInputBorder(
              borderSide: BorderSide(color: HudTheme.panelBorder),
            ),
            focusedBorder: const OutlineInputBorder(
              borderSide: BorderSide(color: HudTheme.cyan),
            ),
            suffixIcon: IconButton(
              tooltip: '发送',
              onPressed: send,
              icon: const Icon(Icons.send_rounded, color: HudTheme.cyan),
            ),
          ),
        ),
      ),
    ],
  );
}

class _DuelTimeline extends StatefulWidget {
  const _DuelTimeline({
    required this.entries,
    required this.duelist,
    required this.myController,
  });
  final List<DuelLogEntry> entries;
  final bool duelist;
  final int myController;
  @override
  State<_DuelTimeline> createState() => _DuelTimelineState();
}

class _DuelTimelineState extends State<_DuelTimeline> {
  int? side;
  @override
  Widget build(BuildContext context) {
    final me = widget.myController;
    final rows = widget.entries.reversed
        .where(
          (e) =>
              side == null ||
              e.player == side ||
              e.action == DuelAction.turn ||
              e.action == DuelAction.phase,
        )
        .toList();
    return Column(
      children: [
        Row(
          children: [
            for (final id in <int?>[null, me, 1 - me])
              Expanded(
                child: TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: id == side
                        ? HudTheme.gold
                        : HudTheme.textSecondary,
                    backgroundColor: id == side
                        ? HudTheme.gold.withValues(alpha: .12)
                        : null,
                  ),
                  onPressed: () => setState(() => side = id),
                  child: Text(
                    id == null
                        ? '全部'
                        : !widget.duelist
                        ? 'P${id + 1}'
                        : id == me
                        ? '我方'
                        : '对方',
                  ),
                ),
              ),
          ],
        ),
        Expanded(
          child: rows.isEmpty
              ? const Center(child: Text('等待决斗操作'))
              : ListView.builder(
                  key: ValueKey(side),
                  reverse: true,
                  itemCount: rows.length,
                  padding: const EdgeInsets.all(10),
                  itemBuilder: (context, i) {
                    final e = rows[i];
                    if (e.action == DuelAction.turn ||
                        e.action == DuelAction.phase) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        child: Text(
                          e.action == DuelAction.turn
                              ? 'TURN  ${e.turn}   ${e.name ?? ""} 的回合'
                              : e.text,
                          textAlign: TextAlign.center,
                          style: HudTheme.body.copyWith(color: HudTheme.gold),
                        ),
                      );
                    }
                    final tint = e.player == null
                        ? HudTheme.gold
                        : e.player == me
                        ? HudTheme.cyan
                        : HudTheme.danger;
                    final label = switch (e.action) {
                      DuelAction.draw => '抽卡',
                      DuelAction.summon => '召唤',
                      DuelAction.attack => '攻击',
                      DuelAction.chain => '连锁',
                      DuelAction.move => '移动',
                      DuelAction.setCard => '盖放',
                      DuelAction.lp => 'LP',
                      _ => '记录',
                    };
                    final code = e.code ?? 0;
                    return Container(
                      padding: const EdgeInsets.all(9),
                      margin: const EdgeInsets.only(bottom: 6),
                      decoration: HudTheme.panel(),
                      child: Row(
                        children: [
                          if (code > 0) ...[
                            InkWell(
                              onTap: () => showDialog<void>(
                                context: context,
                                builder: (ctx) => Dialog(
                                  backgroundColor: HudTheme.bgDeep,
                                  child: InkWell(
                                    onTap: () => Navigator.pop(ctx),
                                    child: CardImage(
                                      code: code,
                                      width: 320,
                                      height: 464,
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                ),
                              ),
                              child: CardImage(
                                code: code,
                                width: 38,
                                height: 55,
                              ),
                            ),
                            const SizedBox(width: 9),
                          ],
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '$label   ${e.name ?? "系统"}',
                                  style: HudTheme.caption.copyWith(color: tint),
                                ),
                                Text(e.text, style: HudTheme.body),
                                if (e.amount case final amount?)
                                  Text(
                                    'LP ${amount > 0 ? "+" : ""}$amount',
                                    style: HudTheme.title.copyWith(
                                      color: amount > 0
                                          ? HudTheme.heal
                                          : HudTheme.danger,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
