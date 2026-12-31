import 'dart:async';
import 'dart:math' as math;

import 'package:biz/duel/field/card_confirm_provider.dart';
import 'package:biz/settings/ygo_settings_provider.dart';
import 'package:biz/duel/field/duel_attack_provider.dart';
import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/duel/field/duel_card_info_provider.dart';
import 'package:biz/duel/field/duel_chain_provider.dart';
import 'package:biz/duel/field/duel_log_provider.dart';
import 'package:biz/duel/field/duel_lp_provider.dart';
import 'package:biz/duel/field/duel_status_provider.dart';
import 'package:biz/duel/field/inspector_provider.dart';
import 'package:biz/duel/field/random_event_provider.dart';
import 'package:biz/duel/field/select_provider.dart';
import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/duel/states/duel_board_state.dart';
import 'package:biz/duel/states/playmat_resolved_action.dart';
import 'package:biz/duel/states/random_event_state.dart';
import 'package:biz/duel/states/select/select_prompt.dart';
import 'package:biz/duel/states/select_state.dart';
import 'package:biz/util/action_resolve.dart';
import 'package:biz/util/field_zone_key.dart';
import 'package:biz/widgets/card_image.dart';
import 'package:duelink/duelink.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../cards.dart' show CardBack;
import '../hud.dart';
import '../kit.dart';
import 'panels.dart';

part 'cards.dart';
part 'console.dart';
part 'decision.dart';
part 'display.dart';

/// Only ephemeral presentation (hover, pile, pending places) lives here.
/// All game mutations come from the message router and legal command list.
class LiveField extends ConsumerStatefulWidget {
  const LiveField({super.key, required this.onExit, required this.speed});
  final VoidCallback onExit;
  final int speed;
  @override
  ConsumerState<LiveField> createState() => _LiveState();
}

class _LiveState extends ConsumerState<LiveField> {
  int? hover, pinned;
  List<int> revealed = const [];
  Timer? randomTimeout;
  Timer? summonTimeout;
  SummonEffectEvent? summon;

  @override
  void dispose() {
    randomTimeout?.cancel();
    summonTimeout?.cancel();
    super.dispose();
  }

  String? selected, pile;
  List<PlaymatResolvedAction> commands = const [];
  final places = <String>{};
  late DuelBoardState board;
  late SelectState prompt;
  late SelectPromptMode mode;
  late bool player;
  late Set<String> targets, chosen;
  late Set<int> handTargets, handChosen;
  SelectNotifier get sender => ref.read(selectProvider.notifier);
  DuelCardInfoNotifier get data => ref.read(duelCardInfoProvider.notifier);

  bool _current(int generation) =>
      mounted &&
      player &&
      ref.read(duelRoomProvider).stage is RoomInDuel &&
      ref.read(selectProvider).generation == generation &&
      ref.read(selectProvider).hasActivePrompt;

  void _inspect(int? code) {
    if (code != null && code > 0) unawaited(data.ensureCardInfo(code));
    setState(() => hover = code);
  }

  void _click(
    String id,
    int code,
    List<PlaymatResolvedAction> actions,
    int generation,
  ) {
    if (_current(generation)) {
      if (mode == SelectPromptMode.place && targets.contains(id)) {
        final count = (prompt.currentSelect as PlacePrompt).min;
        setState(() {
          if (!places.add(id)) places.remove(id);
        });
        if (places.length == count) {
          sender.respondPlaceKeys(places.toList(), generation: generation);
        }
        return;
      }
      if (mode == SelectPromptMode.inline && sender.respondSelect(id)) return;
    }
    if (code > 0) unawaited(data.ensureCardInfo(code));
    setState(() {
      selected = id;
      pinned = code;
      commands = _current(generation) ? actions : const [];
    });
  }

  void _openPile(String key) => setState(() {
    _resetMenu();
    pile = pile == key ? null : key;
  });
  void _resetMenu() {
    selected = null;
    commands = const [];
    pinned = null;
    hover = null;
  }

  @override
  Widget build(BuildContext context) {
    final room = ref.watch(duelRoomProvider);
    player = room.selfType.isDuelist;
    board = ref.watch(duelBoardProvider);
    prompt = ref.watch(selectProvider);
    mode = player ? ref.watch(selectPromptModeProvider) : SelectPromptMode.none;
    // Tapping a slot alone cannot disambiguate two effects of one card.
    if (mode == SelectPromptMode.inline &&
        prompt.currentSelect is ChainPrompt) {
      final choices = prompt.currentSelect!.options;
      if (choices.map(optionZoneKey).toSet().length != choices.length) {
        mode = SelectPromptMode.modal;
      }
    }
    ref.listen(randomEventProvider, (_, next) {
      randomTimeout?.cancel();
      if (next.event != null && next.event is! RpsChallenge) {
        randomTimeout = Timer(const Duration(milliseconds: 1700), () {
          if (mounted && ref.read(randomEventProvider).tick == next.tick) {
            ref.read(randomEventProvider.notifier).dismiss();
          }
        });
      }
    });
    ref.listen(duelBoardProvider.select((s) => s.summonEffectEvent), (
      _,
      event,
    ) {
      summonTimeout?.cancel();
      summon = event;
      if (event != null) {
        summonTimeout = Timer(const Duration(milliseconds: 1300), () {
          if (mounted) setState(() => summon = null);
        });
      }
    });
    ref.listen(
      selectProvider.select((s) => (s.generation, s.hasActivePrompt)),
      (_, next) {
        summon = null;
        _resetMenu();
        places.clear();
        pile = null;
      },
    );
    ref.listen(duelBoardProvider, (_, next) => _resetMenu());
    targets = mode == SelectPromptMode.place
        ? ref.watch(placeTargetFieldKeysProvider)
        : ref.watch(inlineSelectableFieldKeysProvider);
    chosen = ref.watch(inlineSelectedFieldKeysProvider);
    handTargets = ref.watch(inlineSelectableHandSequencesProvider);
    handChosen = ref.watch(inlineSelectedHandSequencesProvider);
    ref.watch(duelCardInfoProvider.select((s) => s.version));
    final status = ref.watch(duelStatusProvider);
    final lp = ref.watch(duelLpProvider);
    final confirm = ref.watch(cardConfirmProvider);
    final random = ref.watch(randomEventProvider);
    final me = board.myController;
    final effect = summon;
    // Snapshot only the cards confirmed by this packet. A later shuffle
    // must not reveal the next occupant of the same hand index or slot.
    ref.listen(
      cardConfirmProvider.select(
        (s) => (
          s.confirmedHandSequences,
          s.confirmedFieldSlotKeys,
          s.confirmedHandOwner,
        ),
      ),
      (_, next) {
        final (indices, keys, owner) = next;
        final now = ref.read(duelBoardProvider);
        final hand = owner == now.myController
            ? now.selfHand
            : now.opponentHand;
        revealed = [
          for (final key in keys)
            if (now.fieldCards[key]?.code case final int code when code > 0)
              code,
          for (final i in indices)
            if (i >= 0 && i < hand.length && hand[i] > 0) hand[i],
        ];
      },
    );
    final myTurn = status.currentPlayer == me;
    // The shared counter starts at MSG_START and increments at the first
    // MSG_NEW_TURN. Keep its raw value for team seat rotation in playerNameOf.
    final turnNumber = math.max(1, status.turnCount - 1);
    final code = hover ?? pinned ?? 0;
    final phase = switch (status.phase) {
      DuelPhase.idle => '准备中',
      DuelPhase.dp => '抽卡',
      DuelPhase.sp => '准备',
      DuelPhase.m1 => '主要 I',
      DuelPhase.bp => '战斗',
      DuelPhase.m2 => '主要 II',
      DuelPhase.ep => '结束',
    };
    String name(int controller) => board.playerNameOf(
      controller,
      room.players,
      turnCount: status.turnCount,
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          left: 26,
          top: 18,
          child: RiderHud(
            player: name(me),
            life: lp.selfLp,
            startLife: lp.startLp,
            time: status.selfTimeLeft,
            hand: board.selfHand.length,
            deck: board.selfDeck,
            grave: board.selfGrave,
          ),
        ),
        Positioned(
          right: 26,
          top: 18,
          child: RiderHud(
            rival: true,
            player: name(1 - me),
            life: lp.opponentLp,
            startLife: lp.startLp,
            time: status.opponentTimeLeft,
            hand: board.opponentHand.length,
            deck: board.oppDeck,
            grave: board.oppGrave,
          ),
        ),
        Positioned(
          top: 12,
          left: 460,
          right: 460,
          child: Center(
            child: Plate(
              edge: myTurn ? ice : amber,
              cut: 20,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 42,
                  vertical: 17,
                ),
                child: Text(
                  'TURN  $turnNumber     /     ${myTurn ? "我方" : "对方"}   ·   $phase',
                  style: type(27, italic: true),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 25,
          width: 316,
          top: 156,
          bottom: 240,
          child: _CardReadout(code),
        ),
        Positioned(left: 348, right: 348, top: 102, child: _formation(true)),
        Positioned(
          left: 348,
          right: 348,
          bottom: 249,
          child: _formation(false),
        ),
        Positioned(left: 357, right: 357, top: 327, child: _instruction()),
        Positioned(
          left: 353,
          right: 353,
          bottom: 8,
          height: 224,
          child: _hand(),
        ),
        Positioned(
          right: 25,
          width: 316,
          top: 156,
          bottom: 240,
          child: _telemetry(),
        ),
        Positioned(
          right: 25,
          width: 316,
          bottom: 14,
          height: 211,
          child: _actions(),
        ),
        Positioned(
          left: 25,
          width: 316,
          bottom: 19,
          child: Column(
            children: [
              SpeedHud(widget.speed),
              const SizedBox(height: 14),
              Row(
                children: [
                  RideButton(
                    '退出',
                    width: 115,
                    height: 53,
                    onTap: widget.onExit,
                  ),
                  const Spacer(),
                  if (player)
                    _chainMode()
                  else
                    Text('观战中', style: type(22, color: ice)),
                ],
              ),
            ],
          ),
        ),
        if (effect != null && !prompt.hasActivePrompt && random.event == null)
          _SummonProjection(key: ValueKey(effect.id), event: effect),
        if (random.event is RpsChallenge && player)
          ColoredBox(
            color: Colors.black54,
            child: handPanel(
              '卡片效果要求出拳',
              ref.read(randomEventProvider.notifier).respondRockPaperScissors,
            ),
          )
        else if (random.event case final event? when !prompt.hasActivePrompt)
          _Judgement(event),
        if (revealed.isNotEmpty && !prompt.hasActivePrompt)
          Positioned(
            top: 335,
            left: 353,
            right: 353,
            child: IgnorePointer(
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 15,
                    children: [
                      for (final code in revealed) _RevealCard(code, '展示卡片'),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (confirm.isFloatPreview &&
            confirm.floatPreviewIndex < confirm.floatPreviewCodes.length)
          Positioned(
            right: 362,
            top: 325,
            child: IgnorePointer(
              child: _RevealCard(
                confirm.floatPreviewCodes[confirm.floatPreviewIndex],
                confirm.floatPreviewIsExtra ? '额外卡组顶' : '卡组顶',
              ),
            ),
          ),
        if (mode == SelectPromptMode.modal && prompt.currentSelect != null)
          _Decision(key: ValueKey(prompt.generation), state: prompt)
        else if (confirm.confirmPanel case final panel?
            when random.event is! RpsChallenge)
          _RevealedCards(
            key: ObjectKey(panel),
            title: panel.title,
            codes: panel.codes,
            dismiss: ref.read(cardConfirmProvider.notifier).dismissConfirmPanel,
          ),
      ],
    );
  }
}
