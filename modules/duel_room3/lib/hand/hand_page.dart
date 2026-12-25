import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/duel/states/duel_room_state.dart';
import 'package:biz/settings/ygo_settings_provider.dart';
import 'package:duel_room3/util/util.dart';
import 'package:duelink/duelink.dart' hide CardInfo, ConnectionState;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../widgets/matchup.dart';
import '../theme/duel_style.dart';
import '../theme/hud_theme.dart';
import '../widgets/phase_status_bar.dart';
import '../widgets/room_layout.dart';
import '../widgets/duel_backdrop.dart';
import 'widgets/hand_button.dart';
import 'widgets/hand_circle.dart';

/// 猜拳页（RoomSelectingHand / RoomHandResult）：只有阶段内容与倒计时。
class HandPage3D extends ConsumerWidget {
  const HandPage3D({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final room = ref.watch(duelRoomProvider);
    final stage = room.stage;
    final autoHand = ref.watch(ygoSettingsProvider.select((s) => s.autoHand));
    // 观战者没有出拳动作，进度条暗示的「到点自动出拳」对他不成立。
    final showProgress =
        room.selfType.isDuelist &&
        stage is RoomSelectingHand &&
        !autoHand &&
        room.myHandResult == null;
    Widget content = const SizedBox.shrink();
    if (stage is RoomSelectingHand) {
      content = _buildRps(room, ref);
    } else if (stage is RoomHandResult) {
      content = _buildResult(room, stage);
    }
    return DuelRoomBackdrop(
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final layout = RoomLayout.of(box);
            return Padding(
              padding: EdgeInsets.symmetric(
                horizontal: layout.inset,
                vertical: layout.gap,
              ),
              child: Column(
                children: [
                  Expanded(
                    child: Matchup(
                      room: room,
                      child: RoomReveal(
                        key: ValueKey(stage.runtimeType),
                        child: content,
                      ),
                    ),
                  ),
                  if (showProgress)
                    WaitingPhaseStatusBar(room: room, stage: stage),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildRps(DuelRoomState room, WidgetRef ref) {
    final notifier = ref.read(duelRoomProvider.notifier);
    void choose(HandType hand) {
      final current = ref.read(duelRoomProvider);
      if (current.stage is RoomSelectingHand &&
          current.myHandResult == null &&
          current.selfType.isDuelist) {
        notifier.sendHand(hand);
      }
    }

    final chosen = room.myHandResult != null;
    // 观战者不能出拳：隐藏按钮（不然点了会向服务端发一个非法动作），
    // 「你 / 对手」「已出拳，等待对方」也都说不通，改用 M1 / M2 指代。
    final isDuelist = room.selfType.isDuelist;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact =
            constraints.maxHeight < 310 || constraints.maxWidth < 300;
        final handSize = compact ? 60.0 : 84.0;
        final btnW = compact
            ? 64.0
            : (constraints.maxWidth * .26).clamp(76.0, 116.0);
        final btnH = compact ? 52.0 : 78.0;
        return Center(
          child: SingleChildScrollView(
            primary: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '猜拳 · 决定先后攻',
                  style: HudTheme.title.copyWith(
                    color: duelGold,
                    fontSize: compact ? 16 : 22,
                    letterSpacing: 2,
                  ),
                ),
                SizedBox(height: compact ? 6 : 16),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Column(
                      children: [
                        HandCircle(
                          size: handSize,
                          highlight: true,
                          hand: room.myHandResult,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          isDuelist ? '你' : '1 号位',
                          style: HudTheme.caption.copyWith(fontSize: 11),
                        ),
                      ],
                    ),
                    Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: compact ? 10 : 18,
                      ),
                      child: Text(
                        'VS',
                        style: HudTheme.title.copyWith(
                          color: duelGold,
                          fontStyle: FontStyle.italic,
                          fontSize: compact ? 18 : 28,
                        ),
                      ),
                    ),
                    Column(
                      children: [
                        HandCircle(size: handSize),
                        const SizedBox(height: 6),
                        Text(
                          isDuelist ? '对手' : '2 号位',
                          style: HudTheme.caption.copyWith(fontSize: 11),
                        ),
                      ],
                    ),
                  ],
                ),
                SizedBox(height: compact ? 6 : 16),
                if (isDuelist) ...[
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      HandButton(
                        width: btnW,
                        height: btnH,
                        icon: Icons.circle_outlined,
                        label: '石头',
                        enabled: !chosen,
                        onTap: () => choose(HandType.rock),
                      ),
                      const SizedBox(width: 10),
                      HandButton(
                        width: btnW,
                        height: btnH,
                        icon: Icons.content_cut,
                        label: '剪刀',
                        enabled: !chosen,
                        onTap: () => choose(HandType.scissors),
                      ),
                      const SizedBox(width: 10),
                      HandButton(
                        width: btnW,
                        height: btnH,
                        icon: Icons.back_hand_outlined,
                        label: '布',
                        enabled: !chosen,
                        onTap: () => choose(HandType.paper),
                      ),
                    ],
                  ),
                  SizedBox(height: compact ? 8 : 12),
                  Text(
                    chosen ? '已出拳，等待对方…' : '双方选择中 · 倒计时结束后自动出拳',
                    style: HudTheme.caption.copyWith(
                      fontSize: 11,
                      color: chosen ? duelHeal : duelCyan,
                    ),
                  ),
                ] else
                  Text(
                    '双方出拳中 · 倒计时结束后自动判定',
                    style: HudTheme.caption.copyWith(
                      fontSize: 11,
                      color: duelCyan,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildResult(DuelRoomState room, RoomHandResult result) {
    final outcome = rpsOutcome(result.myHand, result.opponentHand);
    // 观战者没有立场：不判「你胜出 / 对手胜出」，只报平局或「n 号位胜出」。
    final isDuelist = room.selfType.isDuelist;
    final title = switch (outcome) {
      1 => isDuelist ? '你胜出' : '1 号位胜出',
      -1 => isDuelist ? '对手胜出' : '2 号位胜出',
      _ => '平局 · 重新出拳',
    };
    final color = switch (outcome) {
      1 => duelHeal,
      -1 => duelDanger,
      _ => duelSub,
    };
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact =
            constraints.maxHeight < 310 || constraints.maxWidth < 300;
        final handSize = compact ? 60.0 : 84.0;
        return Center(
          child: SingleChildScrollView(
            primary: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('出拳结果', style: HudTheme.title),
                SizedBox(height: compact ? 10 : 16),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Column(
                      children: [
                        HandCircle(
                          size: handSize,
                          hand: result.myHand,
                          highlight: outcome == 1,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${isDuelist ? '你' : '1 号位'} · '
                          '${_handName(result.myHand)}',
                          style: HudTheme.caption.copyWith(fontSize: 11),
                        ),
                      ],
                    ),
                    Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: compact ? 10 : 18,
                      ),
                      child: Text(
                        'VS',
                        style: HudTheme.title.copyWith(
                          color: duelGold,
                          fontStyle: FontStyle.italic,
                          fontSize: compact ? 18 : 28,
                        ),
                      ),
                    ),
                    Column(
                      children: [
                        HandCircle(
                          size: handSize,
                          hand: result.opponentHand,
                          highlight: outcome == -1,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${isDuelist ? '对手' : '2 号位'} · '
                          '${_handName(result.opponentHand)}',
                          style: HudTheme.caption.copyWith(fontSize: 11),
                        ),
                      ],
                    ),
                  ],
                ),
                SizedBox(height: compact ? 10 : 16),
                Text(
                  title,
                  style: HudTheme.title.copyWith(color: color, fontSize: 14),
                ),
                const SizedBox(height: 6),
                Text(
                  outcome == 0
                      ? '平局后重新猜拳'
                      : '${outcome == 1 ? '1' : '2'} 号位优先选择',
                  style: HudTheme.caption.copyWith(fontSize: 11),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _handName(int hand) => switch (hand) {
    1 => '剪刀',
    2 => '石头',
    3 => '布',
    _ => '—',
  };
}
