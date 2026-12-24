import 'package:duelink/duelink.dart';
import 'package:flutter/material.dart';
import '../../duel_room_layout.dart';
import '../../theme/celestial_art.dart';
import '../../theme/duel_theme.dart';

class PlayerSlot extends StatelessWidget {
  const PlayerSlot({
    super.key,
    required this.seat,
    required this.player,
    required this.isMe,
    required this.canKick,
    required this.onKick,
  });
  final int seat;
  final PlayerInfo? player;
  final bool isMe, canKick;
  final VoidCallback onKick;

  @override
  Widget build(BuildContext context) {
    final spec = DuelRoomLayout.of(context);
    final s = spec.stageBodyScale;
    final right = seat.isOdd;
    final tone = right ? DuelTheme.rose : DuelTheme.aqua;
    final accent = player == null ? DuelTheme.textMuted : tone;
    final ready = player?.ready == true;
    final crest = 149 * s;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(9),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(accent.withAlpha(48), DuelTheme.panel),
            DuelTheme.background,
          ],
        ),
        border: Border.all(color: accent.withAlpha(130)),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -5,
            bottom: 0,
            child: Opacity(
              opacity: player == null ? .3 : .88,
              child: CustomPaint(
                size: Size.square(crest),
                painter: DragonCrest(accent, flip: !right),
              ),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    DuelTheme.background.withAlpha(159),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(16 * s, 0, 10, 16 * s),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 48 * s,
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'P${seat + 1}${isMe ? "   ·   我" : ""}',
                          style: DuelTheme.caption.copyWith(
                            color: accent,
                            letterSpacing: 1.4,
                            fontSize: 13 * s,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (player?.host == true) ...[
                        SizedBox(width: 8 * s),
                        Icon(
                          Icons.workspace_premium_rounded,
                          size: 15 * s,
                          color: DuelTheme.gold,
                        ),
                        Text(
                          '房主',
                          style: TextStyle(
                            color: DuelTheme.gold,
                            fontSize: 12 * s,
                          ),
                        ),
                      ],

                      if (canKick)
                        IconButton(
                          tooltip: '踢出玩家',
                          onPressed: onKick,
                          icon: Icon(
                            Icons.person_remove_outlined,
                            size: 18 * s,
                            color: DuelTheme.textBody,
                          ),
                        ),
                    ],
                  ),
                ),
                SizedBox(height: 29 * s),
                Tooltip(
                  message: player?.name ?? '',
                  child: Text(
                    player?.name ?? '等待加入',
                    style: TextStyle(
                      color: player == null
                          ? DuelTheme.textSecondary
                          : Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 21 * s,
                      shadows: const [
                        Shadow(color: Colors.black, blurRadius: 5),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(height: 7),
                Row(
                  children: [
                    Icon(
                      ready ? Icons.check_circle : Icons.circle_outlined,
                      size: 14 * s,
                      color: ready ? DuelTheme.ready : DuelTheme.textSecondary,
                    ),
                    SizedBox(width: 6 * s),
                    Text(
                      player == null
                          ? '空席'
                          : ready
                          ? '已准备'
                          : '未准备',
                      style: TextStyle(
                        fontSize: 13 * s,
                        color: ready
                            ? DuelTheme.ready
                            : DuelTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
