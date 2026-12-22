import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/duel/states/duel_room_state.dart';
import 'package:biz/settings/ygo_settings_provider.dart';
import 'package:duel_room1/hand/widgets/select_hand.dart';
import 'package:duel_room1/widgets/stage_selection_panel_host.dart';
import 'package:duelink/duelink.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:duel_room1/theme/duel_theme.dart';

/// ② 猜拳页（含出拳结果）。
class HandPage extends ConsumerStatefulWidget {
  const HandPage({super.key});

  @override
  ConsumerState<HandPage> createState() => _HandPageState();
}

class _HandPageState extends ConsumerState<HandPage> {
  HandType? _sent;
  bool _wasResult = false;

  void _send(HandType hand) {
    ref.read(duelRoomProvider.notifier).sendHand(hand);
    setState(() => _sent = hand);
  }

  static String _handEmoji(int? value) => switch (HandType.of(value ?? 0)) {
    HandType.scissors => '✌️',
    HandType.rock => '✊',
    HandType.paper => '🖐️',
    HandType.unknown => '❓',
  };

  static String _handName(int? value) => switch (HandType.of(value ?? 0)) {
    HandType.scissors => '剪刀',
    HandType.rock => '石头',
    HandType.paper => '布',
    HandType.unknown => '未知',
  };

  static bool _beats(int a, int b) =>
      (a == 2 && b == 1) || (a == 1 && b == 3) || (a == 3 && b == 2);

  @override
  Widget build(BuildContext context) {
    final room = ref.watch(duelRoomProvider);
    final autoHand = ref.watch(ygoSettingsProvider.select((s) => s.autoHand));
    final isResult = room.stage is RoomHandResult;
    if (_wasResult && !isResult) _sent = null;
    _wasResult = isResult;

    return ColoredBox(
      color: DuelTheme.panelHigh,
      child: StageSelectionPanelHost(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                '猜拳定先攻',
                maxLines: 2,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: DuelTheme.gold,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 14),
              if (isResult)
                _buildResult(room)
              else
                _buildSelecting(room, autoHand),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSelecting(DuelRoomState room, bool autoHand) {
    final sent = _sent;
    final enabled = !autoHand;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        HandSelect(enabled: enabled && sent == null, onSendHand: _send),
        const SizedBox(height: 10),
        Text(
          sent != null
              ? '已出拳：' + _handName(sent.value) + '，等待对方出拳…'
              : enabled
              ? '请出拳！'
              : '自动猜拳中…',
          style: const TextStyle(color: Color(0xFF8CA6C4), fontSize: 13),
          maxLines: 2,
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _buildResult(DuelRoomState room) {
    final my = room.myHandResult ?? 0;
    final op = room.opponentHandResult ?? 0;
    final String outcome;
    final Color outcomeColor;
    final bool iLose;
    if (my == op) {
      outcome = '平局，重新猜拳…';
      outcomeColor = Colors.amber;
      iLose = false;
    } else if (_beats(my, op)) {
      outcome = '你赢了！';
      outcomeColor = Colors.greenAccent;
      iLose = false;
    } else {
      outcome = '你输了…';
      outcomeColor = const Color(0xFF9AA7B8);
      iLose = true;
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _handSide('我方', my),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 18),
              child: Text(
                'VS',
                style: TextStyle(
                  color: Color(0xFF8CA6C4),
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            _handSide('对方', op),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          outcome,
          maxLines: 2,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: outcomeColor,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (iLose) ...[
          const SizedBox(height: 6),
          const Text(
            '等待对方选择先后攻…',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFF8CA6C4), fontSize: 13),
          ),
        ],
      ],
    );
  }

  Widget _handSide(String label, int value) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(_handEmoji(value), style: const TextStyle(fontSize: 36)),
      const SizedBox(height: 4),
      Text(
        label + ' · ' + _handName(value),
        style: const TextStyle(color: Color(0xFFD8E2EE), fontSize: 13),
      ),
    ],
  );
}
