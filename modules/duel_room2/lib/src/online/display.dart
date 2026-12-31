part of 'live_field.dart';

/// The same cut-corner card reader is used on the track and in a selection.
class _CardReadout extends ConsumerWidget {
  const _CardReadout(this.code);
  final int code;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(duelCardInfoProvider.select((s) => s.version));
    final data = ref.read(duelCardInfoProvider.notifier);
    final card = code > 0 ? data.getCardInfo(code) : null;
    return Plate(
      cut: 18,
      edge: ice,
      child: Padding(
        padding: const EdgeInsets.all(17),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text('CARD   /   SCAN', style: number(19, ice)),
                  ),
                ),
                if (code > 0) Text('#$code', style: number(15, silver)),
              ],
            ),
            const SizedBox(height: 15),
            if (code <= 0) ...[
              const Spacer(),
              const Icon(Icons.style_outlined, size: 62, color: ice),
              const SizedBox(height: 24),
              Text(
                code == 0 ? '悬停查看  ·  点击锁定' : '未公开卡片',
                textAlign: TextAlign.center,
                style: type(20, color: silver),
              ),
              const Spacer(),
            ] else ...[
              Center(
                child: CardImage(
                  code: code,
                  width: 184,
                  height: 264,
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                card?.name ?? '卡片 $code',
                style: type(24, color: ice),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              if (card != null) ...[
                const SizedBox(height: 7),
                Text(
                  card.typeText,
                  style: type(16, color: silver),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (card.isMonster)
                  Padding(
                    padding: const EdgeInsets.only(top: 9),
                    child: Text(
                      'ATK  ${card.attack}     ${card.isLink ? "LINK  ${card.level}" : "DEF  ${card.defense}"}',
                      style: number(20, amber),
                    ),
                  ),
                const Divider(color: Colors.white24, height: 24),
                Expanded(
                  child: SingleChildScrollView(
                    key: ValueKey(code),
                    child: Text(
                      card.desc,
                      style: type(18, height: 1.5, weight: FontWeight.w500),
                    ),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _RevealCard extends StatelessWidget {
  const _RevealCard(this.code, this.title);
  final int code;
  final String title;
  @override
  Widget build(BuildContext context) => Plate(
    edge: amber,
    child: Padding(
      padding: const EdgeInsets.all(11),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, style: type(18, color: amber)),
          const SizedBox(height: 9),
          SizedBox(
            width: 136,
            height: 194,
            child: code > 0
                ? CardImage(code: code, fit: BoxFit.contain)
                : const CardBack(amber),
          ),
        ],
      ),
    ),
  );
}

class _Judgement extends StatelessWidget {
  const _Judgement(this.event);
  final RandomEvent event;
  @override
  Widget build(BuildContext context) {
    final text = switch (event) {
      CoinToss(:final results) =>
        '硬币    ${results.map((v) => v == 1 ? "正面" : "反面").join("   /   ")}',
      DiceRoll(:final results) => '骰子    ${results.join("   /   ")}',
      RandomSelected(:final count) => '随机选中   $count   张',
      RpsReveal(:final mine, :final theirs) =>
        '${handName(mine)}    VS    ${handName(theirs)}',
      RpsChallenge() => '等待出拳',
    };
    return IgnorePointer(
      child: Center(
        child: Plate(
          edge: amber,
          child: Padding(
            padding: const EdgeInsets.all(25),
            child: Text(text, style: type(32, color: amber)),
          ),
        ),
      ),
    );
  }
}

class _RevealedCards extends ConsumerStatefulWidget {
  const _RevealedCards({
    super.key,
    required this.title,
    required this.codes,
    required this.dismiss,
  });
  final String title;
  final List<int> codes;
  final VoidCallback dismiss;
  @override
  ConsumerState<_RevealedCards> createState() => _RevealState();
}

class _RevealState extends ConsumerState<_RevealedCards> {
  int? code;
  @override
  Widget build(BuildContext context) => _ChoiceDeck(
    title: widget.title,
    code: code ?? widget.codes.firstOrNull ?? 0,
    actions: [
      RideButton('已查看', width: 226, primary: true, onTap: widget.dismiss),
    ],
    child: GridView.extent(
      maxCrossAxisExtent: 170,
      mainAxisSpacing: 15,
      crossAxisSpacing: 15,
      childAspectRatio: .69,
      children: [
        for (final c in widget.codes)
          MouseRegion(
            onEnter: (_) {
              setState(() => code = c);
              if (c > 0) {
                ref.read(duelCardInfoProvider.notifier).ensureCardInfo(c);
              }
            },
            child: GestureDetector(
              onTap: () => setState(() => code = c),
              child: c > 0
                  ? CardImage(code: c, fit: BoxFit.contain)
                  : const CardBack(ice),
            ),
          ),
      ],
    ),
  );
}

/// Keep the LP bars and the track in view. Only the centre accepts input.
class _ChoiceDeck extends StatelessWidget {
  const _ChoiceDeck({
    required this.title,
    required this.code,
    required this.actions,
    required this.child,
  });
  final String title;
  final int code;
  final List<Widget> actions;
  final Widget child;
  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0x73011126),
    child: Center(
      child: SizedBox(
        width: 1460,
        height: 738,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: 323, child: _CardReadout(code)),
            const SizedBox(width: 19),
            Expanded(
              child: Plate(
                cut: 31,
                edge: ice,
                child: Padding(
                  padding: const EdgeInsets.all(31),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('R2    /    DUEL LINK', style: number(19, ice)),
                      const SizedBox(height: 12),
                      Text(
                        title,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: type(25, height: 1.3),
                      ),
                      const Divider(color: Colors.white24, height: 34),
                      Expanded(child: child),
                      if (actions.isNotEmpty) ...[
                        const SizedBox(height: 15),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          spacing: 16,
                          children: actions,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// A real summon is represented by its public card art. Never substitute a
/// challenge monster for a network card, even if the artwork fails to load.
class _SummonProjection extends StatelessWidget {
  const _SummonProjection({super.key, required this.event});
  final SummonEffectEvent event;

  @override
  Widget build(BuildContext context) {
    final title = switch (event.type) {
      SummonEffectType.normal => '通常召唤',
      SummonEffectType.special => '特殊召唤',
      SummonEffectType.flip => '反转召唤',
      SummonEffectType.set => '盖放',
      SummonEffectType.ritual => '仪式召唤',
      SummonEffectType.fusion => '融合召唤',
      SummonEffectType.synchro => '同调召唤',
      SummonEffectType.xyz => '超量召唤',
      SummonEffectType.link => '连接召唤',
    };
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Positioned(
      left: 464,
      top: 344,
      child: IgnorePointer(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: reduced ? 1 : 0, end: 1),
          duration: const Duration(milliseconds: 325),
          curve: Curves.easeOutCubic,
          child: _RevealCard(
            event.type == SummonEffectType.set ? 0 : event.code,
            title,
          ),
          builder: (_, t, card) => Opacity(
            opacity: t,
            child: Transform.translate(
              offset: Offset(80 * (1 - t), 44 * (1 - t)),
              child: Transform.scale(scale: .78 + .22 * t, child: card),
            ),
          ),
        ),
      ),
    );
  }
}
