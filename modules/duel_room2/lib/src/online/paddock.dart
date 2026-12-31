part of 'room.dart';

class _Paddock extends ConsumerStatefulWidget {
  const _Paddock(this.room, this.notify, this.server);
  final Uri? server;
  final DuelRoomState room;
  final ValueChanged<String?> notify;
  @override
  ConsumerState<_Paddock> createState() => _PaddockState();
}

class _PaddockState extends ConsumerState<_Paddock> {
  final input = TextEditingController();
  bool working = false;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> _update(Future<String?> Function() change) async {
    if (working) return;
    setState(() => working = true);
    try {
      widget.notify(await change());
    } catch (e) {
      widget.notify('无法更新卡组 · $e');
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final room = widget.room;
    final driver = ref.read(duelRoomProvider.notifier);
    final decks = room.availableDecks.map((d) => d.deckName).toSet();
    final competing = room.selfType.isDuelist;
    final messages = ref.watch(duelChatProvider).messages;
    final settings = ref.watch(ygoSettingsProvider);
    final locked = room.isSelfReady || working;
    return Center(
      child: SizedBox(
        width: 1380,
        height: 770,
        child: Column(
          children: [
            Row(
              children: [
                Text('R2   /   GRID', style: number(37, ice)),
                const SizedBox(width: 28),
                Expanded(
                  child: Text(
                    room.roomName ?? '骑行决斗',
                    style: type(39),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (room.roomId != null)
                  SelectableText('#${room.roomId}', style: number(25)),
                if (room.roomId != null && widget.server != null)
                  ShareInviteButton(
                    link: DuelInvite.buildLink(
                      room.roomId!,
                      host: widget.server!.host,
                      port: widget.server!.port,
                    ),
                  ),
                const SizedBox(width: 36),
                Text(
                  '观战   ${room.observerCount}',
                  style: type(22, color: silver),
                ),
              ],
            ),
            const SizedBox(height: 30),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 3,
                    child: Plate(
                      cut: 24,
                      edge: ice,
                      child: Padding(
                        padding: const EdgeInsets.all(34),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text('发车席位', style: type(28)),
                            const SizedBox(height: 16),
                            Expanded(
                              child: ListView(
                                children: [
                                  for (final p in room.players)
                                    Container(
                                      height: 78,
                                      margin: const EdgeInsets.only(bottom: 9),
                                      color: Colors.white10,
                                      child: Row(
                                        children: [
                                          const SizedBox(width: 18),
                                          Text(
                                            '0${p.pos + 1}',
                                            style: number(
                                              33,
                                              p.pos == room.selfType.slot
                                                  ? ice
                                                  : amber,
                                            ),
                                          ),
                                          const SizedBox(width: 20),
                                          Expanded(
                                            child: Text(
                                              '${p.name}${p.pos == room.selfType.slot ? "   ·   我" : ""}',
                                              style: type(24),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          Text(
                                            p.ready ? '已准备' : '待准备',
                                            style: type(
                                              20,
                                              color: p.ready ? ice : silver,
                                            ),
                                          ),
                                          if (room.isHost &&
                                              p.pos != room.selfType.slot)
                                            IconButton(
                                              tooltip: '移出房间',
                                              color: silver,
                                              onPressed: () =>
                                                  driver.kickPlayer(p.pos),
                                              icon: const Icon(
                                                Icons.person_remove_outlined,
                                              ),
                                            ),
                                          const SizedBox(width: 18),
                                        ],
                                      ),
                                    ),
                                  if (room.players.length < 2)
                                    Text(
                                      '等待对手加入…',
                                      style: type(21, color: silver),
                                    ),
                                ],
                              ),
                            ),
                            if (competing) ...[
                              DropdownButton<String>(
                                dropdownColor: midnight,
                                style: type(23),
                                isExpanded: true,
                                value: decks.contains(room.selectedDeckName)
                                    ? room.selectedDeckName
                                    : null,
                                hint: Text(
                                  decks.isEmpty ? '暂无可用卡组' : '选择出战卡组',
                                  style: type(22, color: silver),
                                ),
                                items: [
                                  for (final name in decks)
                                    DropdownMenuItem(
                                      value: name,
                                      child: Text(
                                        name,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                ],
                                onChanged: locked
                                    ? null
                                    : (name) => _update(
                                        () async => (await driver.selectDeck(
                                          name,
                                        )).error,
                                      ),
                              ),
                              if (room.invalidationDeckResult?.isNotEmpty ==
                                  true)
                                Text(
                                  room.invalidationDeckResult!.join('   '),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: type(17, color: amber),
                                ),
                              Row(
                                children: [
                                  Switch(
                                    value: settings.autoHand,
                                    onChanged: locked
                                        ? null
                                        : driver.setAutoHandEnabled,
                                    activeThumbColor: ice,
                                  ),
                                  Text('自动猜拳', style: type(19)),
                                  const SizedBox(width: 24),
                                  Switch(
                                    value: settings.autoTurnOrder,
                                    onChanged: locked
                                        ? null
                                        : driver.setAutoTurnOrderEnabled,
                                    activeThumbColor: ice,
                                  ),
                                  Text('自动先后攻', style: type(19)),
                                ],
                              ),
                            ],
                            const SizedBox(height: 17),
                            Row(
                              children: [
                                RideButton(
                                  competing ? '转为观战' : '加入决斗',
                                  width: 211,
                                  onTap: locked
                                      ? null
                                      : competing
                                      ? driver.becomeObserver
                                      : driver.becomeDuelist,
                                ),
                                const Spacer(),
                                if (competing)
                                  RideButton(
                                    working
                                        ? '校验中'
                                        : room.isSelfReady
                                        ? '取消准备'
                                        : '准备出战',
                                    width: 265,
                                    primary: !room.isSelfReady,
                                    onTap: working
                                        ? null
                                        : () => _update(driver.toggleReady),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 24),
                  Expanded(
                    flex: 2,
                    child: Plate(
                      cut: 24,
                      edge: amber,
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text('车队通信', style: type(28, color: amber)),
                            const SizedBox(height: 18),
                            Expanded(
                              child: ListView.builder(
                                reverse: true,
                                itemCount: messages.length,
                                itemBuilder: (_, i) {
                                  final m = messages[messages.length - i - 1];
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 13),
                                    child: Text(
                                      '${m.name}    ${m.message}',
                                      style: type(21, height: 1.4),
                                    ),
                                  );
                                },
                              ),
                            ),
                            TextField(
                              controller: input,
                              style: type(22),
                              maxLength: 128,
                              decoration: InputDecoration(
                                hintText: '输入消息，回车发送',
                                hintStyle: type(20, color: silver),
                                counterText: '',
                              ),
                              onSubmitted: (value) {
                                if (value.trim().isNotEmpty) {
                                  ref
                                      .read(duelChatProvider.notifier)
                                      .sendChat(value.trim());
                                }
                                input.clear();
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
