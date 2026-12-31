part of 'live_field.dart';

/// A new generation gets a new State, including the selection order and
/// the pending card search. Never carry indices from one question to another.
class _Decision extends ConsumerStatefulWidget {
  const _Decision({super.key, required this.state});
  final SelectState state;
  @override
  ConsumerState<_Decision> createState() => _DecisionState();
}

class _DecisionState extends ConsumerState<_Decision> {
  final order = <int>[];
  late final counts = List.filled(question.options.length, 0);
  int? inspected;
  int request = 0;
  List<SelectOption> matches = const [];
  String? searchStatus;
  SelectPrompt get question => widget.state.currentSelect!;
  int get generation => widget.state.generation;
  SelectNotifier get sender => ref.read(selectProvider.notifier);
  DuelCardInfoNotifier get data => ref.read(duelCardInfoProvider.notifier);
  bool get active =>
      mounted &&
      ref.read(duelRoomProvider).stage is RoomInDuel &&
      ref.read(duelRoomProvider).selfType.isDuelist &&
      ref.read(selectProvider).generation == generation &&
      ref.read(selectProvider).hasActivePrompt;

  @override
  void initState() {
    super.initState();
    if (question is AnnounceCardPrompt) {
      unawaited(_search(''));
    } else if (!_plain) {
      data.preloadCardInfos(question.options.map((o) => o.code).toSet());
    }
  }

  bool get _plain =>
      question is AnnounceRacePrompt ||
      question is AnnounceAttribPrompt ||
      question is AnnounceNumberPrompt ||
      question is OptionPrompt;

  Future<void> _search(String keyword) async {
    final id = ++request;
    final restricted = widget.state.announceCardDeclarableCodes;
    setState(() {
      matches = const [];
      searchStatus = '搜索中…';
    });
    try {
      final cards = keyword.trim().isEmpty
          ? await sender.loadDeclarableCards()
          : await sender.searchAnnounceCards(keyword);
      if (!mounted || id != request) return;
      setState(() {
        matches = [
          for (final card in cards)
            SelectOption(code: card.code, label: card.name),
        ];
        if (keyword.isEmpty && restricted != null && matches.isEmpty) {
          matches = [for (final c in restricted) SelectOption(code: c)];
        }
        searchStatus = matches.isNotEmpty
            ? null
            : keyword.isEmpty
            ? '输入卡名后按回车'
            : '没有可宣言的卡片';
      });
    } catch (_) {
      if (mounted && id == request) setState(() => searchStatus = '查询失败，请重试');
    }
  }

  void _inspect(int code) {
    if (code > 0) unawaited(data.ensureCardInfo(code));
    setState(() => inspected = code);
  }

  int get _limit => switch (question) {
    ChainPrompt(:final options) =>
      ref.read(ygoSettingsProvider).chainMultiSelect ? options.length : 1,
    SumPrompt(max: 0, :final options) => options.length,
    AnnounceRacePrompt(:final requiredCount) ||
    AnnounceAttribPrompt(:final requiredCount) => requiredCount,
    _ => question.max ?? 1,
  };
  int get _total => counts.fold(0, (a, b) => a + b);
  bool get _valid => switch (question) {
    ChainPrompt() => order.isNotEmpty,
    SortPrompt() ||
    AnnounceRacePrompt() ||
    AnnounceAttribPrompt() => order.length == _limit,
    CounterPrompt(:final counterRequired) => _total == counterRequired,
    _ => question.canConfirmSelection(order.toSet()),
  };
  int get _mask => order.fold(0, (mask, i) => mask | question.options[i].code);

  void _submit() {
    if (!active || !_valid) return;
    switch (question) {
      case CardPrompt():
        sender.respondSelectCard(order, generation: generation);
      case TributePrompt():
        sender.respondSelectTribute(order, generation: generation);
      case ChainPrompt():
        sender.respondChainOrder(order, generation: generation);
      case CounterPrompt():
        sender.respondSelectCounter(counts, generation: generation);
      case SumPrompt():
        sender.respondSelectSum(order, generation: generation);
      case SortPrompt():
        // The engine wants original index -> rank, not rank -> index.
        sender.respondSortCard(
          List.generate(order.length, order.indexOf),
          generation: generation,
        );
      case AnnounceRacePrompt():
        sender.respondAnnounceRace(_mask, generation: generation);
      case AnnounceAttribPrompt():
        sender.respondAnnounceAttrib(_mask, generation: generation);
      default:
        break;
    }
  }

  void _choose(int i, SelectOption option) {
    if (!active) return;
    switch (question) {
      case AnnounceCardPrompt():
        sender.respondAnnounceCard(option.code, generation: generation);
      case AnnounceNumberPrompt():
        sender.respondAnnounceNumber(i, generation: generation);
      case OptionPrompt():
        sender.respondSelectOption(i, generation: generation);
      case PositionPrompt():
        sender.respondSelectPosition(option.position!, generation: generation);
      case UnselectPrompt():
        sender.respondSelectUnselectCard(i, generation: generation);
      default:
        setState(() {
          if (order.remove(i)) return;
          if (_limit == 1) order.clear();
          if (order.length < _limit) order.add(i);
        });
    }
  }

  Widget _tile(int i, SelectOption option) {
    final q = question;
    final rank = order.indexOf(i);
    final counter = q is CounterPrompt;
    final current = counter ? counts[i] : 0;
    final previously =
        q is UnselectPrompt && q.initialSelectedIndices.contains(i);
    final picked = rank >= 0 || previously || current > 0;
    final effect = q is ChainPrompt ? sender.chainEffectLabel(i) : null;
    final name =
        effect ??
        option.label ??
        (option.code > 0
            ? data.getCardInfo(option.code)?.name ?? '#${option.code}'
            : '未公开卡片');
    final zone = switch (option.zone) {
      CARD_ZONE_DECK => '卡组',
      CARD_ZONE_HAND => '手牌',
      CARD_ZONE_MZONE => '怪兽',
      CARD_ZONE_SZONE => '魔陷',
      CARD_ZONE_EXTRA => '额外',
      CARD_ZONE_GRAVE => '墓地',
      CARD_ZONE_REMOVED => '除外',
      _ => '',
    };
    final me = ref.read(duelBoardProvider).myController;
    final subtitle = [
      if (q is ChainPrompt) '效果 ${i + 1}',
      if (zone.isNotEmpty)
        '${option.controller == me ? "我" : "对"} · $zone ${option.sequence + 1}',
      if (option.level != null)
        '×${option.level}${(option.level2 ?? 0) > 0 ? "/${option.level2}" : ""}',
      if (option.overlaySequence != null) '素材 ${option.overlaySequence! + 1}',
    ].join('  ');
    return MouseRegion(
      onEnter: _plain ? null : (_) => _inspect(option.code),
      child: Plate(
        cut: 12,
        edge: picked ? ice : Colors.white30,
        color: picked ? const Color(0xff164860) : ink,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: ValueKey('r2-choice-$i'),
            onTap: counter
                ? () => _inspect(option.code)
                : () => _choose(i, option),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (!_plain)
                    Expanded(
                      child: Stack(
                        alignment: Alignment.topLeft,
                        children: [
                          Center(
                            child: option.code > 0
                                ? RotatedBox(
                                    quarterTurns:
                                        (option.position ?? 0) & POS_DEFENSE !=
                                            0
                                        ? 1
                                        : 0,
                                    child: CardImage(
                                      code: option.code,
                                      width: 126,
                                      height: 181,
                                      fit: BoxFit.contain,
                                    ),
                                  )
                                : const AspectRatio(
                                    aspectRatio: .69,
                                    child: CardBack(ice),
                                  ),
                          ),
                          if (picked && !counter)
                            ColoredBox(
                              color: ice,
                              child: Padding(
                                padding: const EdgeInsets.all(5),
                                child: Text(
                                  previously ? '已选' : '0${rank + 1}',
                                  style: number(21, ink),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  if (!_plain) const SizedBox(height: 6),
                  _ChoiceLabel(name, picked: picked, plain: _plain),
                  if (subtitle.isNotEmpty)
                    FittedBox(
                      child: Text(subtitle, style: type(16, color: amber)),
                    ),
                  if (counter)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.remove, color: white),
                          onPressed: current == 0
                              ? null
                              : () => setState(() => counts[i]--),
                        ),
                        Text('$current', style: number(22, ice)),
                        IconButton(
                          icon: const Icon(Icons.add, color: white),
                          onPressed:
                              current >= (option.level ?? 0) ||
                                  _total >= q.counterRequired
                              ? null
                              : () => setState(() => counts[i]++),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = question;
    final options = q is AnnounceCardPrompt ? matches : q.options;
    final cancel = q.cancelLabel(cancelable: widget.state.cancelable);
    final yesNo = q is YesNoPrompt || q is EffectYnPrompt;
    final direct =
        yesNo ||
        q is AnnounceCardPrompt ||
        q is AnnounceNumberPrompt ||
        q is OptionPrompt ||
        q is PositionPrompt ||
        q is UnselectPrompt;
    final title = switch (q) {
      PositionPrompt() => '选择表示形式',
      YesNoPrompt() => '是否执行？',
      EffectYnPrompt() => '是否发动效果？',
      AnnounceCardPrompt() => '宣言卡片',
      AnnounceNumberPrompt() => '宣言数值',
      AnnounceRacePrompt() => '宣言种族   ${order.length} / $_limit',
      AnnounceAttribPrompt() => '宣言属性   ${order.length} / $_limit',
      ChainPrompt() => _limit == 1 ? '选择连锁效果' : '按发动顺序选择连锁效果',
      OptionPrompt() => '选择效果',
      SortPrompt() => '依次选择卡片排序    ${order.length} / $_limit',
      CounterPrompt(:final counterRequired) =>
        '移除指示物   $_total / $counterRequired',
      _ => q.defaultHintText(order.length),
    };
    final hint = widget.state.hint;
    return _ChoiceDeck(
      title: hint == null || hint.isEmpty ? title : '$title    /    $hint',
      code: inspected ?? (_plain ? 0 : options.firstOrNull?.code ?? 0),
      actions: [
        if (cancel != null)
          RideButton(
            cancel,
            width: 186,
            onTap: () {
              if (active) sender.cancelSelect();
            },
          ),
        if (q is UnselectPrompt && q.finishable)
          RideButton(
            '完成',
            width: 216,
            primary: true,
            onTap: () {
              if (active) {
                sender.respondSelectUnselectCard(null, generation: generation);
              }
            },
          ),
        if (!direct)
          RideButton(
            '确认',
            width: 222,
            primary: true,
            onTap: _valid ? _submit : null,
          ),
      ],
      child: yesNo
          ? Center(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 25,
                children: [
                  for (final yes in [false, true])
                    RideButton(
                      yes ? '是' : '否',
                      width: 250,
                      primary: yes,
                      onTap: () {
                        if (!active) return;
                        if (q is EffectYnPrompt) {
                          sender.respondSelectEffectYn(
                            yes,
                            generation: generation,
                          );
                        } else {
                          sender.respondSelectYesNo(
                            yes,
                            generation: generation,
                          );
                        }
                      },
                    ),
                ],
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (q is AnnounceCardPrompt)
                  TextField(
                    autofocus: true,
                    onSubmitted: _search,
                    style: type(22),
                    decoration: InputDecoration(
                      hintText: '搜索卡片',
                      hintStyle: type(20, color: silver),
                      prefixIcon: const Icon(Icons.search, color: ice),
                    ),
                  ),
                if (q is SumPrompt && q.mustOptions.isNotEmpty)
                  Text(
                    '必选素材    ${q.mustOptions.map((o) => data.getCardInfo(o.code)?.name ?? o.code).join("  /  ")}',
                    style: type(18, color: amber),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                if (searchStatus != null)
                  Text(searchStatus!, style: type(21, color: silver)),
                Expanded(
                  child: GridView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: _plain ? 2 : 5,
                      mainAxisExtent: _plain
                          ? 114
                          : q is CounterPrompt
                          ? 276
                          : 254,
                      mainAxisSpacing: 13,
                      crossAxisSpacing: 12,
                    ),
                    itemCount: options.length,
                    itemBuilder: (_, i) => _tile(i, options[i]),
                  ),
                ),
              ],
            ),
    );
  }
}

class _ChoiceLabel extends StatelessWidget {
  const _ChoiceLabel(this.text, {required this.picked, required this.plain});
  final String text;
  final bool picked, plain;
  @override
  Widget build(BuildContext context) => Tooltip(
    message: text,
    child: Text(
      text,
      maxLines: plain ? 3 : 2,
      textAlign: TextAlign.center,
      overflow: TextOverflow.ellipsis,
      style: type(plain ? 21 : 17, color: picked ? ice : white),
    ),
  );
}
