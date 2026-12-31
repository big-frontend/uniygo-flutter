part of 'live_field.dart';

extension _TrackCards on _LiveState {
  Widget _surface({
    required String id,
    required int code,
    required Widget child,
    required List<PlaymatResolvedAction> actions,
    bool target = false,
    bool marked = false,
    bool rival = false,
    bool attacked = false,
  }) {
    final generation = prompt.generation;
    final accent = rival ? amber : ice;
    final lit = player && (target || actions.isNotEmpty);
    final color = marked
        ? Colors.yellowAccent
        : attacked
        ? Colors.redAccent
        : lit
        ? ice
        : selected == id
        ? white
        : accent.withValues(alpha: 0.46);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => _inspect(code),
      onExit: (_) => _inspect(null),
      child: GestureDetector(
        key: ValueKey(id),
        behavior: HitTestBehavior.opaque,
        onTap: () => _click(id, code, actions, generation),
        child: Container(
          margin: const EdgeInsets.all(3),
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: target ? const Color(0xdb116277) : const Color(0xe0091427),
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              width: marked || lit || attacked ? 3 : 1.5,
              color: color,
            ),
            boxShadow: lit || marked
                ? [
                    BoxShadow(
                      color: color.withValues(alpha: .45),
                      blurRadius: 13,
                    ),
                  ]
                : null,
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              child,
              if (marked)
                const Positioned(
                  right: 0,
                  top: 0,
                  child: Icon(
                    Icons.check_circle,
                    color: Colors.yellowAccent,
                    size: 22,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _formation(bool rival) {
    final controller = rival ? 1 - board.myController : board.myController;
    final accent = rival ? amber : ice;
    final attack = ref.watch(duelAttackProvider);
    Widget slot(int zone, int index, String label) {
      final id = zoneKeyOf(controller, zone, index);
      final card = board.fieldCards[id];
      final down = card != null && card.position & POS_FACEDOWN != 0;
      final hidden = down && (rival || !player);
      final code = hidden ? -1 : card?.code ?? 0;
      final actions = card == null
          ? const <PlaymatResolvedAction>[]
          : resolveFieldActions(
              card,
              prompt,
              board,
            ).where((a) => a.sequence == index).toList();
      final monster = zone == CARD_ZONE_MZONE;
      final defense =
          monster && card != null && card.position & POS_DEFENSE != 0;
      final info = code > 0 ? data.getCardInfo(code) : null;
      final stats = card == null
          ? ''
          : [
              if (card.disabled) '无效',
              if (card.overlayCount > 0) '素材 ${card.overlayCount}',
              if (card.counters.isNotEmpty)
                '指示物 ${card.counters.values.reduce((a, b) => a + b)}',
            ].join(' ');
      final child = card == null
          ? Center(
              child: Text(
                label,
                style: number(17, accent.withValues(alpha: .75)),
              ),
            )
          : Row(
              children: [
                Expanded(
                  flex: monster ? 5 : 2,
                  child: Center(
                    child: RotatedBox(
                      quarterTurns: defense ? 1 : 0,
                      child: AspectRatio(
                        aspectRatio: .69,
                        child: down || code <= 0
                            ? CardBack(accent, locked: true)
                            : CardImage(code: code, fit: BoxFit.cover),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 3),
                Expanded(
                  flex: 5,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (monster && !down) ...[
                        FittedBox(
                          child: Text(
                            '${card.attack ?? info?.attack ?? "?"}',
                            style: number(18, defense ? white : accent),
                          ),
                        ),
                        FittedBox(
                          child: Text(
                            (card.link ?? 0) > 0
                                ? 'L ${card.link}'
                                : '${card.defense ?? info?.defense ?? "?"}',
                            style: number(17, defense ? accent : silver),
                          ),
                        ),
                      ] else
                        Flexible(
                          child: Text(
                            down ? '盖放' : info?.name ?? card.name ?? '#$code',
                            style: type(14),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      if (stats.isNotEmpty)
                        FittedBox(
                          child: Text(stats, style: type(15, color: amber)),
                        ),
                    ],
                  ),
                ),
              ],
            );
      return SizedBox(
        width: 128,
        height: monster ? 111 : 64,
        child: _surface(
          id: id,
          code: code,
          child: child,
          actions: actions,
          rival: rival,
          target: targets.contains(id),
          marked: chosen.contains(id) || places.contains(id),
          attacked:
              attack.isActive &&
              (attack.lastAttackFrom == id || attack.lastAttackTo == id),
        ),
      );
    }

    Widget row(bool monsters) {
      final cells = <Widget>[
        if (!monsters) slot(CARD_ZONE_SZONE, 5, '场地'),
        if (monsters)
          slot(CARD_ZONE_MZONE, 5, 'EX 1')
        else
          slot(CARD_ZONE_SZONE, 6, 'P L'),
        for (var i = 0; i < 5; i++)
          slot(
            monsters ? CARD_ZONE_MZONE : CARD_ZONE_SZONE,
            i,
            monsters ? 'M ${i + 1}' : 'S ${i + 1}',
          ),
        if (monsters)
          slot(CARD_ZONE_MZONE, 6, 'EX 2')
        else
          slot(CARD_ZONE_SZONE, 7, 'P R'),
        if (!monsters) const SizedBox(width: 128),
      ];
      return Row(
        mainAxisSize: MainAxisSize.min,
        textDirection: rival ? TextDirection.rtl : TextDirection.ltr,
        children: cells,
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [row(!rival), row(rival)],
    );
  }

  Widget _hand() {
    final cards = board.selfHand;
    return LayoutBuilder(
      builder: (context, box) {
        final width = (box.maxWidth / math.max(cards.length, 1)).clamp(
          85.0,
          149.0,
        );
        return Center(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (i, code) in cards.indexed)
                  SizedBox(
                    width: width,
                    child: _surface(
                      id: zoneKeyOf(board.myController, CARD_ZONE_HAND, i),
                      code: player ? code : 0,
                      target: handTargets.contains(i),
                      marked: handChosen.contains(i),
                      actions: handActionsForSequence(i, prompt, board),
                      child: player && code > 0
                          ? Column(
                              children: [
                                Expanded(
                                  child: CardImage(
                                    code: code,
                                    width: width - 14,
                                    height: 184,
                                    fit: BoxFit.contain,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  data.getCardInfo(code)?.name ?? '#$code',
                                  style: type(17),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            )
                          : const CardBack(ice, locked: true),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
