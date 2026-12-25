import 'package:biz/duel/states/duel_room_state.dart';
import 'package:flutter/material.dart';

import '../lobby/widgets/player_card.dart';
import 'player_seats.dart';
import 'room_layout.dart';

/// 两端同宽，中央优先保留三枚出拳按钮的宽度。窗口很窄时两侧仅保留紧凑席位。
class Matchup extends StatelessWidget {
  const Matchup({
    super.key,
    required this.room,
    required this.child,
    this.lobby = false,
    this.onChangeDeck,
    this.onShowDeckCheck,
    this.onInvite,
  });
  final DuelRoomState room;
  final Widget child;
  final bool lobby;
  final VoidCallback? onChangeDeck, onShowDeckCheck, onInvite;

  @override
  Widget build(BuildContext context) {
    final seats = PlayerSeats.of(room);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1440),
        child: LayoutBuilder(
          builder: (context, box) {
            final layout = RoomLayout.of(box);
            final side =
                ((box.maxWidth - 2 * layout.gap - (lobby ? 192 : 264)) / 2)
                    .clamp(0.0, box.maxWidth * (lobby ? .29 : .26));
            Widget team(bool ally) => SizedBox(
              width: side,
              child: PlayerCard(
                room: room,
                isAlly: ally,
                seats: ally ? seats.left : seats.right,
                lobby: lobby,
                onChangeDeck: onChangeDeck,
                onShowDeckCheck: onShowDeckCheck,
                onInvite: onInvite,
              ),
            );
            return Row(
              children: [
                team(true),
                SizedBox(width: layout.gap),
                Expanded(child: child),
                SizedBox(width: layout.gap),
                team(false),
              ],
            );
          },
        ),
      ),
    );
  }
}
