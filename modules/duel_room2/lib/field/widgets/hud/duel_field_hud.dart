import 'dart:ui';

import 'package:biz/service_providers.dart';
import 'package:duelink/duelink.dart' show PlayerInfo;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:biz/duel/field/duel_board_provider.dart';
// 只为 teamDisplayName / seatsOfTeam 等顶层纯函数。
import 'package:biz/duel/states/duel_field_helpers.dart';
import 'package:biz/duel/field/duel_hud_provider.dart';
import '../../../duel_room_exit.dart';
import 'phase_bar.dart';
import 'player_status_card.dart';

/// 顶部 HUD：返回按钮 + 双方 PlayerStatusCard + PhaseBar。
///
/// 玩家名从 [players] 解析，其余字段直连 duelBoardProvider（场地卡与各区
/// 计数）与 duelHudProvider（LP/回合/计时）；打开区域浏览器（墓地/除外/额外）
/// 与退出决斗分别经 [onOpenMultiCardInspector] / backHomeDialog 处理。
class DuelFieldHud extends ConsumerWidget {
  const DuelFieldHud({
    super.key,
    required this.players,
    required this.isMyTurn,
    required this.onOpenMultiCardInspector,
  });

  final List<PlayerInfo> players;
  final bool isMyTurn;
  final void Function(String zoneKey) onOpenMultiCardInspector;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 本 HUD 同时消费场地事实（手牌张数/各区计数/控制者）与双方状态
    // （LP/LP 增量/回合数/计时）：分别订阅两个子 provider，不再订阅整份快照。
    final board = ref.watch(duelBoardProvider);
    final hud = ref.watch(duelHudProvider);
    final mc = board.myController;
    // 引擎玩家编号 → 队伍 → 座位名字：tag（双打）模式引擎只看到两个
    // 「玩家」（队伍 0/1），同队两名队友的名字以 " / " 连接展示；
    // 1v1 时每队恰好一个座位，输出与旧的 pos 精确匹配一致。
    // 见 teamOfSeat / seatsOfTeam / teamDisplayName。
    // 引擎编号 → 队伍/座位经 teamOfEnginePlayer 的「myController ↔ mySeat」
    // 锚点映射：服务端猜拳 TPResult 可能交换 players[]（引擎编号 ≠ 座位号），
    // 直接拿引擎编号当座位会把名字与 LP 错位（观感即"生命值对调"）。
    // 座位映射需要的玩家列表来自 hud 子状态（与旧的整份快照口径一致）。
    final selfName = teamDisplayName(
      board.teamOfEnginePlayer(mc, hud.players),
      players,
      fallback: '我方',
    );
    final oppName = teamDisplayName(
      board.teamOfEnginePlayer(1 - mc, hud.players),
      players,
      fallback: '对方',
    );
    final turnTimeLeft = hud.currentPlayer == mc
        ? hud.selfTimeLeft
        : hud.opponentTimeLeft;
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        bottom: false,
        minimum: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Row(
          children: [
            _hudIconButton(
              icon: Icons.arrow_back,
              tooltip: '返回',
              onPressed: () {
                backHomeDialog(
                  context: context,
                  ref: ref,
                  title: '退出决斗',
                  content: '是否确认退出当前决斗？',
                );
              },
            ),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.topCenter,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PlayerStatusCard(
                      name: oppName,
                      lp: hud.opponentLp,
                      lpDelta: hud.opponentLpDelta,
                      lpEventId: hud.opponentLpEventId,
                      isSelf: false,
                      isActiveTurn: !isMyTurn,
                      handCount: board.opponentHand.length,
                      deckCount: board.oppDeck,
                      extraCount: board.oppExtra,
                      graveCount: board.oppGrave,
                      removedCount: board.oppRemoved,
                      onExtraTap: () => onOpenMultiCardInspector('opp_extra'),
                      onGraveTap: () => onOpenMultiCardInspector('opp_grave'),
                      onRemovedTap: () => onOpenMultiCardInspector('opp_removed'),
                    ),
                    const SizedBox(width: 16),
                    PhaseBar(
                      turnCount: hud.turnCount,
                      isMyTurn: isMyTurn,
                      leftTimeSeconds: turnTimeLeft,
                    ),
                    const SizedBox(width: 16),
                    PlayerStatusCard(
                      name: selfName,
                      lp: hud.selfLp,
                      lpDelta: hud.selfLpDelta,
                      lpEventId: hud.selfLpEventId,
                      isSelf: true,
                      isActiveTurn: isMyTurn,
                      handCount: board.selfHand.length,
                      deckCount: board.selfDeck,
                      extraCount: board.selfExtra,
                      graveCount: board.selfGrave,
                      removedCount: board.selfRemoved,
                      onExtraTap: () => onOpenMultiCardInspector('self_extra'),
                      onGraveTap: () => onOpenMultiCardInspector('self_grave'),
                      onRemovedTap: () => onOpenMultiCardInspector('self_removed'),
                    ),
                  ],
                ),
              ),
            ),
            _hudIconButton(
              icon: Icons.settings,
              tooltip: '设置',
              onPressed: () {
                final open = ref.read(showYgoSettingsDialogProvider);
                if (open == null) {
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(const SnackBar(content: Text('设置功能不可用')));
                  return;
                }
                open(context);
              },
            ),
            const SizedBox(width: 8),
            _hudIconButton(
              icon: Icons.flag,
              tooltip: '投降',
              onPressed: () => surrenderDialog(context: context, ref: ref),
            ),
            const SizedBox(width: 12),
          ],
        ),
      ),
    );
  }

  Widget _hudIconButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xB8060B14),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: const Color(0x3300F0FF), width: 1.2),
            boxShadow: const [
              BoxShadow(color: Color(0x1A00F0FF), blurRadius: 24),
            ],
          ),
          child: IconButton(
            icon: Icon(icon, color: Colors.white.withValues(alpha: 0.92)),
            tooltip: tooltip,
            onPressed: onPressed,
          ),
        ),
      ),
    );
  }
}
