import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/settings/ygo_settings_provider.dart';
import 'package:duel_room1/hand/widgets/select_hand.dart';
import 'package:duel_room1/widgets/stage_selection_panel_host.dart';
import 'package:duelink/duelink.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:duel_room1/theme/duel_theme.dart';

/// ② 猜拳页（含出拳结果）。
class HandPage extends ConsumerWidget {
  const HandPage({super.key});

  static bool _beats(HandType a, HandType b) => switch ((a, b)) {
    (HandType.rock, HandType.scissors) ||
    (HandType.scissors, HandType.paper) ||
    (HandType.paper, HandType.rock) => true,
    _ => false,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final room = ref.watch(duelRoomProvider);
    final auto = ref.watch(ygoSettingsProvider.select((s) => s.autoHand));
    // Both manual and automatic sends set myHandResult. A draw resets it.
    final mine = HandType.of(room.myHandResult ?? 0);
    if (room.stage is RoomHandResult) {
      final other = HandType.of(room.opponentHandResult ?? 0);
      final draw = mine == other;
      final win = _beats(mine, other);
      return StageSelectionPanelHost(
        title: draw
            ? '双方平局'
            : win
            ? '猜拳获胜'
            : '猜拳落败',
        caption: 'SHOWDOWN',
        status: draw
            ? '平局，重新猜拳…'
            : win
            ? '你获得了先后攻选择权'
            : '等待对方选择先后攻…',
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 526),
          child: Row(
            children: [
              Expanded(
                child: DuelChoice(
                  label: mine.label,
                  icon: mine.icon,
                  tone: DuelTheme.aqua,
                  hint: '我方',
                  revealed: true,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Text(
                  'VS',
                  style: DuelTheme.display.copyWith(
                    fontStyle: FontStyle.italic,
                    fontSize: 22,
                  ),
                ),
              ),
              Expanded(
                child: DuelChoice(
                  label: other.label,
                  icon: other.icon,
                  tone: DuelTheme.rose,
                  hint: '对方',
                  revealed: true,
                ),
              ),
            ],
          ),
        ),
      );
    }
    final sent = mine != HandType.unknown;
    final enabled = !auto && !sent;
    return StageSelectionPanelHost(
      title: '猜拳定先攻',
      caption: 'HAND SELECTION',
      seconds: enabled ? 5 : null,
      status: sent ? '已出${mine.label}，等待对方出拳…' : '自动猜拳中…',
      child: HandSelect(
        enabled: enabled,
        selected: mine,
        onSendHand: (hand) {
          if (ref.read(duelRoomProvider).myHandResult == null) {
            ref.read(duelRoomProvider.notifier).sendHand(hand);
          }
        },
      ),
    );
  }
}
