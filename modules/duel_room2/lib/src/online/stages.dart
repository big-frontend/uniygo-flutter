part of 'room.dart';

bool _draw(Map<String, Object?> r) =>
    r['winPlayer'] != 0 && r['winPlayer'] != 1;
Widget _reveal(RoomHandResult stage) => ridePanel(
  'GRID    /    REVEAL',
  stage.myHand == stage.opponentHand ? '平局 · 再来一次' : '出拳结果',
  '我方    ${handName(stage.myHand)}        /        对方    ${handName(stage.opponentHand)}',
  [],
);

class _GridChoice extends ConsumerStatefulWidget {
  const _GridChoice();
  @override
  ConsumerState<_GridChoice> createState() => _GridState();
}

class _GridState extends ConsumerState<_GridChoice> {
  bool sent = false;
  @override
  Widget build(BuildContext context) {
    final locked =
        sent || ref.watch(ygoSettingsProvider.select((s) => s.autoTurnOrder));
    return ridePanel(
      'R2   /   POLE POSITION',
      '选择先后攻',
      locked ? '等待服务器确认' : '10 秒后随机选择',
      [
        for (final first in [true, false])
          RideButton(
            first ? '先攻' : '后攻',
            width: 305,
            height: 98,
            icon: first ? Icons.looks_one_outlined : Icons.looks_two_outlined,
            onTap: locked
                ? null
                : () {
                    setState(() => sent = true);
                    ref.read(duelRoomProvider.notifier).sendTp(first);
                  },
          ),
      ],
    );
  }
}

class _PitStop extends ConsumerStatefulWidget {
  const _PitStop(this.room, this.notify);
  final DuelRoomState room;
  final ValueChanged<String?> notify;
  @override
  ConsumerState<_PitStop> createState() => _PitState();
}

class _PitState extends ConsumerState<_PitStop> {
  (SidingZone, int)? pick;
  bool sending = false;
  DuelRoomNotifier get driver => ref.read(duelRoomProvider.notifier);
  void choose(SidingZone zone, int i) {
    final previous = pick;
    if (previous == null ||
        (previous.$1 == SidingZone.side) == (zone == SidingZone.side)) {
      setState(() => pick = previous == (zone, i) ? null : (zone, i));
      return;
    }
    final (battle, index) = zone == SidingZone.side ? previous : (zone, i);
    if (!driver.swapSidingCards(
      battleIndex: index,
      sideIndex: zone == SidingZone.side ? i : previous.$2,
      battleZone: battle,
    )) {
      widget.notify('副卡与换出卡片的分区不匹配');
    }
    setState(() => pick = null);
  }

  Future<void> submit() async {
    if (sending) return;
    setState(() => sending = true);
    try {
      widget.notify(await driver.confirmSiding());
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final room = widget.room;
    final deck = room.sidingDeck;
    if (!room.selfType.isDuelist || room.sidingSubmitted) {
      return ridePanel(
        'PIT STOP   /   ${room.matchScoreLabel}',
        '等待下一局',
        room.sidingAccepted ? '服务器已确认换备' : '等待双方换备完成',
        [],
      );
    }
    if (deck == null) {
      return ridePanel(
        'PIT STOP',
        '局间换备',
        room.sidingInitFailed ? '无法加载本局卡组' : '正在读取本局卡组',
        [
          if (room.sidingInitFailed)
            RideButton('重试', width: 200, onTap: driver.retrySidingInit),
        ],
      );
    }
    return Center(
      child: SizedBox(
        width: 1480,
        height: 946,
        child: Plate(
          edge: ice,
          cut: 30,
          child: Padding(
            padding: const EdgeInsets.all(36),
            child: Column(
              children: [
                Row(
                  children: [
                    Text('局间换备', style: type(38)),
                    const SizedBox(width: 24),
                    Text(
                      'PIT STOP   /   ${room.matchScoreLabel}',
                      style: number(24, ice),
                    ),
                    const Spacer(),
                    Text(
                      '分别选择一张主卡或额外卡与一张副卡，直接交换',
                      style: type(21, color: silver),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Expanded(
                  child: ListView(
                    children: [
                      for (final (zone, label, cards) in [
                        (SidingZone.main, '主卡组', deck.main),
                        (SidingZone.extra, '额外卡组', deck.extra),
                        (SidingZone.side, '副卡组', deck.side),
                      ]) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Text(
                            '$label   ${cards.length}',
                            style: type(
                              21,
                              color: zone == SidingZone.side ? amber : ice,
                            ),
                          ),
                        ),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final (i, card) in cards.indexed)
                              Tooltip(
                                message: card.name,
                                child: InkWell(
                                  key: ValueKey('siding-${zone.name}-$i'),
                                  onTap: sending ? null : () => choose(zone, i),
                                  child: Container(
                                    padding: const EdgeInsets.all(4),
                                    color: pick == (zone, i)
                                        ? ice
                                        : Colors.white12,
                                    child: CardImage(
                                      code: card.code,
                                      width: 63,
                                      height: 91,
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    RideButton(
                      '恢复',
                      width: 175,
                      onTap: sending
                          ? null
                          : () {
                              setState(() => pick = null);
                              driver.resetSiding();
                            },
                    ),
                    const SizedBox(width: 16),
                    RideButton(
                      sending ? '提交中' : '确认换备',
                      primary: true,
                      width: 260,
                      onTap: sending || !room.isSidingCountsValid
                          ? null
                          : submit,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
