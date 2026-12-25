import 'package:biz/duel/states/duel_room_state.dart';
import 'package:duelink/duelink.dart';
import 'package:flutter/material.dart';

import '../../widgets/astral_frame.dart';
import '../../theme/cyber_palette.dart';
import '../../theme/duel_style.dart';
import '../../theme/hud_theme.dart';

/// 席位、准备状态和可用动作均来自同一房间快照。非大厅阶段只显示对阵。
class PlayerCard extends StatelessWidget {
  const PlayerCard({
    super.key,
    required this.room,
    required this.seats,
    required this.isAlly,
    this.onChangeDeck,
    this.onShowDeckCheck,
    this.onInvite,
    this.lobby = false,
  });
  final DuelRoomState room;
  final List<PlayerInfo> seats;
  final bool isAlly, lobby;
  final VoidCallback? onChangeDeck, onShowDeckCheck, onInvite;

  @override
  Widget build(BuildContext context) {
    final tag = room.roomOptions?.mode == RoomMode.tag;
    final mine = isAlly && room.selfType.isDuelist;
    final color = isAlly ? duelCyan : CyberPalette.magenta;
    final side = room.selfType.isDuelist
        ? (isAlly ? '我方' : '对方')
        : (isAlly ? '队伍 1' : '队伍 2');
    return LayoutBuilder(
      builder: (context, box) {
        final short = box.maxHeight < 300 || box.maxWidth < 224;
        final pad = box.maxWidth < 140
            ? 8.0
            : short
            ? 12.0
            : 22.0;
        return AstralFrame(
          key: ValueKey(isAlly ? 'waiting-ally-card' : 'waiting-enemy-card'),
          color: color,
          highlight: seats.isNotEmpty && seats.every((seat) => seat.ready),
          cut: short ? 12 : 22,
          child: SingleChildScrollView(
            primary: false,
            padding: EdgeInsets.all(pad),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (box.maxWidth >= 116) ...[
                      Icon(Icons.auto_awesome, color: color, size: 16),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                        side,
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                        style: HudTheme.body.copyWith(
                          color: color,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (!short)
                      Text(
                        isAlly ? 'SIDE  01' : 'SIDE  02',
                        style: HudTheme.caption,
                      ),
                  ],
                ),
                if (!short && !tag) ...[
                  const SizedBox(height: 8),
                  Center(
                    child: DuelCrest(color: color, size: lobby ? 74 : 104),
                  ),
                ],
                for (int i = 0; i < (tag ? 2 : 1); i++) ...[
                  SizedBox(height: pad),
                  _seat(context, i, short, tag, color),
                ],
                if (lobby && mine) ...[
                  Divider(color: duelBtnLine, height: 2 * pad),
                  _deck(),
                ],
                if (lobby && isAlly && !mine) ...[
                  SizedBox(height: pad),
                  const Text('你正在观战 · 点「转为决斗者」回到席位', style: HudTheme.caption),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _seat(
    BuildContext context,
    int index,
    bool short,
    bool tag,
    Color color,
  ) {
    final player = seats.elementAtOrNull(index);
    final empty = !tag
        ? '等待加入…'
        : isAlly
        ? '等待队友加入…'
        : '等待对手 ${index + 1}加入…';
    final name = player == null
        ? empty
        : player.name.isEmpty
        ? '玩家 ${player.pos + 1}'
        : player.name;
    final ready = player?.ready == true;
    return Row(
      children: [
        if (short || tag) ...[
          DuelCrest(color: color, size: short ? 30 : 44),
          SizedBox(width: short ? 6 : 12),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: short || tag
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: HudTheme.title.copyWith(
                  fontSize: short ? 14 : 21,
                  letterSpacing: 0,
                ),
              ),
              if (player == null && onInvite != null)
                InkWell(
                  onTap: onInvite,
                  child: const SizedBox(
                    height: 44,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '邀请好友 ›',
                        style: TextStyle(color: duelCyan, fontSize: 12),
                      ),
                    ),
                  ),
                )
              else if (player == null)
                const Text('预计 10 秒内匹配', style: HudTheme.caption)
              else if (lobby)
                AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 160),
                  style: DefaultTextStyle.of(context).style
                      .merge(HudTheme.caption)
                      .copyWith(color: ready ? CyberPalette.acid : duelMuted),
                  child: Text(
                    '${player.host ? "房主 · " : ""}${ready ? "已准备" : "未准备"}',
                  ),
                )
              else
                Text('座位 ${player.pos + 1}', style: HudTheme.caption),
            ],
          ),
        ),
      ],
    );
  }

  Widget _deck() {
    final deck = room.availableDecks
        .where((d) => d.deckName == room.selectedDeckName)
        .firstOrNull;
    final errors = room.invalidationDeckResult;
    final invalid = errors?.isNotEmpty ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          key: const ValueKey('waiting-deck-change'),
          onTap: onChangeDeck,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        room.selectedDeckName ?? '未选择卡组',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: HudTheme.body,
                      ),
                      Text(
                        deck == null
                            ? '选择出战卡组'
                            : '主 ${deck.mainCount} · 额 ${deck.extraCount} · 副 ${deck.sideCount}',
                        style: HudTheme.caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                const Text(
                  '更换',
                  style: TextStyle(color: duelCyan, fontSize: 13),
                ),
              ],
            ),
          ),
        ),
        InkWell(
          onTap: invalid ? onShowDeckCheck : null,
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: invalid ? 14 : 4),
            child: Text(
              errors == null
                  ? '卡组未校验'
                  : invalid
                  ? '卡组不合法 ${errors.length} 项'
                  : '禁限表校验通过',
              style: HudTheme.caption.copyWith(
                color: errors == null
                    ? duelMuted
                    : invalid
                    ? duelDanger
                    : duelHeal,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
