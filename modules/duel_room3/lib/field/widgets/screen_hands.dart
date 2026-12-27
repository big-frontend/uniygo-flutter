import '../game/hand_deal.dart';
import 'package:biz/util/chain_departure_stage.dart';
import 'dart:math' as math;
import 'package:biz/duel/field/duel_chain_provider.dart';
import '../util/chain_order_map.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/duel/field/select_provider.dart';
import 'package:biz/duel/field/action_menu_provider.dart';
import 'package:biz/duel/states/action_menu_state.dart';
import 'package:biz/util/field_zone_key.dart';
import 'package:duelink/duelink.dart';
import '../field_interaction.dart';
import 'card/card_widget.dart';

/// 双手牌独立于相机，绘制、命中和菜单锚点共享同一个屏幕矩形。
class ScreenHands extends ConsumerStatefulWidget {
  const ScreenHands({
    super.key,
    required this.input,
    this.stage,
    this.selfDeal,
    this.opponentDeal,
  });
  final HandDeal? selfDeal, opponentDeal;
  final ChainDepartureStage? stage;
  final FieldInteraction input;

  static double handHeight(Size size) => math.min(
    size.height * .18,
    96 * math.min(size.width / 844, size.height / 390),
  );

  // 远端手牌随窗口高度连续缩放，手机保留角标可读性，桌面给魔陷区留白。
  static double _opponentScale(Size size) =>
      .72 - .08 * ((size.height - 390) / (1080 - 390)).clamp(0.0, 1.0);

  static const _visibleFraction = .78;

  /// 以静止手牌的可见边缘为基准，空手时也保留同一位置。
  static Rect lpToastRect(Size size, {required bool self}) {
    final h = handHeight(size);
    final gap = h * .14;
    final height = h * .36;
    final top = self
        ? size.height - h * _visibleFraction - gap - height
        : h * _opponentScale(size) * _visibleFraction + gap;
    return Rect.fromCenter(
      center: Offset(size.width / 2, top + height / 2),
      width: height * 10 / 3,
      height: height,
    );
  }

  static Rect cardRect(
    Size size,
    int count,
    int index, {
    required bool raised,
  }) {
    final h = handHeight(size);
    final w = h * 59 / 86;
    final step = math.min(
      w * .72,
      (size.width * .68 - w) / math.max(1, count - 1),
    );
    final width = raised ? w * 1.24 : w;
    return Rect.fromLTWH(
      size.width / 2 + (index - (count - 1) / 2) * step - width / 2,
      size.height - h * (raised ? 1.26 : _visibleFraction),
      width,
      raised ? h * 1.24 : h,
    );
  }

  // 协议序号不变。对方主卡组在左，第一张落在最右，依次向左发。
  static Rect opponentCardRect(Size size, int count, int index) {
    final own = cardRect(size, count, index, raised: false);
    final scale = _opponentScale(size);
    return Rect.fromLTWH(
      size.width / 2 + (size.width / 2 - own.right) * scale,
      (size.height - own.bottom) * scale,
      own.width * scale,
      own.height * scale,
    );
  }

  @override
  ConsumerState<ScreenHands> createState() => _ScreenHandsState();
}

class _ScreenHandsState extends ConsumerState<ScreenHands> {
  int? hover;

  @override
  Widget build(BuildContext context) {
    final stage = widget.stage;
    final auth = ref.watch(duelBoardProvider);
    final board = stage?.displayBoard ?? auth;
    final failures = stage?.failureMaps(board.myController);
    int display(int i) => stage?.displayHandIndex(board.myController, i) ?? i;
    final indices = <int, int>{
      for (var i = 0; i < auth.selfHand.length; i++) display(i): i,
    };
    final live = ref.watch(duelChainProvider.select((state) => state.chains));
    final chains = stage?.displayChains ?? live;
    final selfChains = chainOrderByHandSequence(
      chains,
      controller: board.myController,
      myController: board.myController,
    );
    final oppChains = chainOrderByHandSequence(
      chains,
      controller: 1 - board.myController,
      myController: board.myController,
    );
    final candidates = ref
        .watch(inlineSelectableHandSequencesProvider)
        .map(display)
        .toSet();
    final selected = ref
        .watch(inlineSelectedHandSequencesProvider)
        .map(display)
        .toSet();
    final owner = ref.watch(actionMenuProvider);
    final menu = owner is HandMenu ? display(owner.sequence) : null;
    // 菜单打开期间，抬起和置顶始终属于同一张手牌。
    final raised = owner == null ? hover : menu;
    final generation = ref.watch(selectProvider.select((s) => s.generation));
    return LayoutBuilder(
      builder: (context, box) {
        final count = board.selfHand.length;
        final visible = widget.selfDeal?.visible(count) ?? count;
        final oppCount = board.opponentHand.length;
        final oppVisible = widget.opponentDeal?.visible(oppCount) ?? oppCount;
        Rect opponentRect(int i) =>
            ScreenHands.opponentCardRect(box.biggest, oppCount, i);
        final order = [
          for (var i = 0; i < visible; i++)
            if (i != raised) i,
          if (raised != null && raised < visible) raised,
        ];
        Rect rect(int i) =>
            ScreenHands.cardRect(box.biggest, count, i, raised: raised == i);

        return Stack(
          clipBehavior: Clip.none,
          children: [
            for (var i = 0; i < oppVisible; i++)
              Positioned.fromRect(
                rect: opponentRect(i),
                child: CardWidget(
                  code: 0,
                  faceDown: true,
                  width: opponentRect(i).width,
                  chainInset: -opponentRect(i).top,
                  chainOnRight: true,
                  chainSequence: oppChains[i],
                  chainFailure: failures?.oppHand[i],
                ),
              ),
            for (final i in order)
              Positioned.fromRect(
                // 题面变化时销毁旧手势，防止松手瞬间命中新题。悬浮换层时保留原卡。
                key: ValueKey((board.myController, i, generation)),
                rect: rect(i),
                child: MouseRegion(
                  onEnter: (_) {
                    setState(() => hover = i);
                  },
                  onExit: (_) {
                    if (hover == i) setState(() => hover = null);
                  },
                  child: IgnorePointer(
                    ignoring: !indices.containsKey(i),
                    child: GestureDetector(
                      key: ValueKey('pick-${board.myController}_2_$i'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        widget.input.pick(
                          zoneKeyOf(
                            board.myController,
                            CARD_ZONE_HAND,
                            indices[i]!,
                          ),
                          started: generation,
                        );
                      },
                      onLongPress: () => widget.input.pick(
                        zoneKeyOf(
                          board.myController,
                          CARD_ZONE_HAND,
                          indices[i]!,
                        ),
                        inspectOnly: true,
                        started: generation,
                      ),
                      onSecondaryTap: () => widget.input.pick(
                        zoneKeyOf(
                          board.myController,
                          CARD_ZONE_HAND,
                          indices[i]!,
                        ),
                        inspectOnly: true,
                        started: generation,
                      ),
                      child: ColorFiltered(
                        colorFilter: ColorFilter.mode(
                          candidates.isNotEmpty && !candidates.contains(i)
                              ? const Color(0xFF50505A)
                              : Colors.white,
                          BlendMode.modulate,
                        ),
                        child: CardWidget(
                          code: board.selfHand[i],
                          chainSequence: selfChains[i],
                          chainFailure: failures?.selfHand[i],
                          faceDown: board.selfHand[i] <= 0,
                          width: rect(i).width,
                          selectable: candidates.contains(i),
                          selected: selected.contains(i) || menu == i,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (widget.selfDeal case final deal?
                when deal.active && deal.deck != null && deal.index < count)
              _flight(
                deal,
                ScreenHands.cardRect(
                  box.biggest,
                  count,
                  deal.index,
                  raised: false,
                ),
                board.selfHand[deal.index],
                true,
              ),
            if (widget.opponentDeal case final deal?
                when deal.active && deal.deck != null && deal.index < oppCount)
              _flight(deal, opponentRect(deal.index), 0, false),
          ],
        );
      },
    );
  }

  Widget _flight(HandDeal deal, Rect target, int code, bool self) {
    final t = deal.progress;
    final u = Curves.easeInOutCubic.transform(t);
    final arc = math.sin(math.pi * t);
    final center =
        Offset.lerp(deal.deck!, target.center, u)! +
        Offset(0, (self ? -1 : 1) * target.height * .42 * arc);
    final width = target.width * (.8 + .2 * u + .08 * arc);
    final flip = self && code > 0;
    return Positioned.fromRect(
      key: ValueKey(('deal', self, deal.index)),
      rect: Rect.fromCenter(
        center: center,
        width: width,
        height: width * 86 / 59,
      ),
      child: IgnorePointer(
        child: Transform.rotate(
          angle: (self ? -.13 : .13) * arc,
          child: Transform.scale(
            scaleX: flip ? math.cos(math.pi * t).abs() : 1,
            child: CardWidget(
              code: code,
              faceDown: !flip || t < .5,
              width: width,
            ),
          ),
        ),
      ),
    );
  }
}
