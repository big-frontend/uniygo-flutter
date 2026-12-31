part of 'live_field.dart';

extension _TrackConsole on _LiveState {
  Widget _chainMode() {
    final mode = prompt.chainResponseMode;
    return RideButton(
      '连锁 · ${switch (mode) {
        ChainResponseMode.always => "全部",
        ChainResponseMode.smart => "智能",
        ChainResponseMode.off => "关闭",
      }}',
      width: 184,
      height: 53,
      onTap: () => sender.setChainResponseMode(
        ChainResponseMode.values[(mode.index + 1) % 3],
      ),
    );
  }

  Widget _instruction() {
    final notice = ref.watch(duelLogProvider).notice?.text;
    final current = prompt.currentSelect;
    final inline = mode == SelectPromptMode.inline;
    final place = mode == SelectPromptMode.place;
    if (!inline && !place && notice == null) return const SizedBox.shrink();
    final cancel = current?.cancelLabel(cancelable: prompt.cancelable);
    final generation = prompt.generation;
    final finish = current?.needsFinishAction == true;
    final hint = place
        ? '选择区域    ${places.length} / ${current?.max}'
        : inline
        ? prompt.selectHint
        : notice!;
    return Center(
      child: Plate(
        edge: ice,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  hint,
                  style: type(22),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (inline && cancel != null) ...[
                const SizedBox(width: 20),
                RideButton(
                  cancel,
                  width: 170,
                  height: 55,
                  onTap: () {
                    if (_current(generation)) sender.cancelSelect();
                  },
                ),
              ],
              if (inline &&
                  (finish || current?.needsConfirmAction == true)) ...[
                const SizedBox(width: 12),
                RideButton(
                  finish ? '完成' : '确认',
                  width: 168,
                  height: 55,
                  primary: true,
                  onTap: !prompt.inlineSelectCanConfirm
                      ? null
                      : () {
                          if (!_current(generation)) return;
                          if (finish) {
                            sender.finishUnselect();
                          } else {
                            sender.confirmSelect();
                          }
                        },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _actions() {
    final phases = resolvePhaseActions(prompt, board);
    final generation = prompt.generation;
    final labels = resolvedActionLabels(
      commands,
      pinned == null ? null : data.getCardInfo(pinned!),
    );
    if (!player || (commands.isEmpty && phases.isEmpty)) {
      return Center(
        child: Text(
          !player
              ? '观战中'
              : prompt.hasActivePrompt
              ? '请选择卡片或区域'
              : '等待对方操作',
          style: type(22),
        ),
      );
    }
    return Plate(
      edge: ice,
      child: ListView(
        padding: const EdgeInsets.all(8),
        children: [
          for (final (i, action) in [...commands, ...phases].indexed)
            Padding(
              padding: const EdgeInsets.all(3),
              child: Material(
                color: i < commands.length ? ice : const Color(0xff193550),
                child: InkWell(
                  onTap: () {
                    if (_current(generation)) {
                      sender.respondCurrentCommand(
                        action.response,
                        generation: generation,
                      );
                    }
                  },
                  child: Container(
                    alignment: Alignment.center,
                    constraints: const BoxConstraints(minHeight: 53),
                    padding: const EdgeInsets.all(7),
                    child: Text(
                      i < commands.length ? labels[i] : action.label,
                      style: type(21, color: i < commands.length ? ink : white),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _telemetry() {
    final logs = ref.watch(duelLogProvider).logs;
    final chains = ref.watch(duelChainProvider).chains;
    final hot = ref.watch(activatableZoneKeysProvider);
    final piles = {
      'opp_grave': ('墓地', board.oppGrave),
      'opp_removed': ('除外', board.oppRemoved),
      'opp_extra': ('额外', board.oppExtra),
      'self_grave': ('墓地', board.selfGrave),
      'self_removed': ('除外', board.selfRemoved),
      'self_extra': ('额外', board.selfExtra),
    };
    final key = pile;
    final selectedPile = piles[key];
    final entries = key == null
        ? null
        : ref.watch(multiCardEntriesProvider(key)).reversed.toList();
    final unknown = selectedPile == null
        ? 0
        : selectedPile.$2 - entries!.length;
    return Plate(
      cut: 18,
      child: Padding(
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final owner in ['opp', 'self']) ...[
              Text(
                owner == 'opp' ? '对方' : '我方',
                style: type(17, color: owner == 'opp' ? amber : ice),
              ),
              const SizedBox(height: 5),
              Row(
                children: [
                  for (final entry in piles.entries.where(
                    (e) => e.key.startsWith(owner),
                  ))
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: Material(
                          color: entry.key == key
                              ? ice
                              : const Color(0xff243750),
                          child: InkWell(
                            key: ValueKey(entry.key),
                            onTap: () => _openPile(entry.key),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 15),
                              child: Text(
                                '${entry.value.$1} ${entry.value.$2}',
                                textAlign: TextAlign.center,
                                style: type(
                                  17,
                                  color: entry.key == key
                                      ? ink
                                      : hot.contains(entry.key)
                                      ? ice
                                      : white,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 11),
            ],
            if (key != null && selectedPile != null) ...[
              Row(
                children: [
                  Text(
                    '${key.startsWith("opp") ? "对方" : "我方"} · ${selectedPile.$1}',
                    style: type(22),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () => _openPile(key),
                    tooltip: '返回战报',
                    icon: const Icon(Icons.close, color: ice),
                  ),
                ],
              ),
              if (unknown > 0)
                Text('另有 $unknown 张未公开', style: type(17, color: silver)),
              Expanded(
                child: GridView.count(
                  key: ValueKey('grid-$key'),
                  crossAxisCount: 3,
                  childAspectRatio: .69,
                  children: [
                    for (final card in entries!)
                      _surface(
                        id: '$key-${card.sequence}',
                        code: card.code,
                        actions: resolveZoneActions(
                          controllerForZoneKey(key, board.myController)!,
                          locationForZoneKey(key)!,
                          card.code,
                          card.sequence,
                          prompt,
                          board,
                        ),
                        child: CardImage(code: card.code, fit: BoxFit.contain),
                      ),
                  ],
                ),
              ),
            ] else ...[
              Text('战报   /   LOG', style: number(22, ice)),
              if (chains.isNotEmpty)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 115),
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final (i, link) in chains.indexed)
                        Text(
                          'C${i + 1}    ${data.getCardInfo(link.code)?.name ?? link.code}  ${link.negated
                              ? "无效"
                              : link.solved
                              ? "已处理"
                              : ""}',
                          style: type(18, color: amber),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 10),
              Expanded(
                child: ListView.builder(
                  reverse: true,
                  itemCount: logs.length,
                  itemBuilder: (_, i) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Text(
                      logs[logs.length - 1 - i],
                      style: type(
                        18,
                        height: 1.35,
                        color: i == 0 ? white : silver,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
