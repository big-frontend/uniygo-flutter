import 'dart:ui';

import 'package:duelink/duelink.dart' show PlayerInfo;
import 'package:flutter/material.dart';

import 'package:biz/duel/states/duel_board_state.dart';
// 只为 teamDisplayName / seatsOfTeam 等顶层纯函数。
import 'package:biz/duel/states/duel_field_helpers.dart';
import 'package:biz/duel/states/duel_status_state.dart';
import 'package:biz/duel/states/duel_lp_state.dart';
import 'phase_bar.dart';
import 'player_status_card.dart';

/// 顶部 HUD：返回按钮 + 双方 PlayerStatusCard + PhaseBar。
///
/// 玩家名从 [players] 解析，其余字段来自外部传入的两份快照：[board]
/// （场地卡与各区计数）与 [hud]（LP/回合/计时）；打开区域浏览器（墓地/
/// 除外/额外）、退出决斗、投降与设置弹窗分别经 [onOpenMultiCardInspector] /
/// [onBack] / [onSurrender] / [openSettings] 由页面注入。
///
/// 本组件是纯展示组件：不在内部读写任何 provider，订阅与动作分发都在
/// 页面（duel_field_page.dart 的对局页状态对象）完成。
class DuelFieldHud extends StatelessWidget {
  const DuelFieldHud({
    super.key,
    required this.players,
    required this.isMyTurn,
    required this.board,
    required this.hud,
    required this.lp,
    required this.onOpenMultiCardInspector,
    required this.onBack,
    required this.onSurrender,
    this.openSettings,
  });

  final List<PlayerInfo> players;
  final bool isMyTurn;

  /// 场地事实快照（duelBoardProvider）：手牌张数/各区计数/控制者编号。
  final DuelBoardState board;

  /// 双方状态快照（duelStatusProvider）：LP/LP 增量/回合数/计时/座位。
  final DuelStatusState hud;

  /// LP 快照（duelLpProvider）：生命值 / 增量 / 事件 id。
  final DuelLpState lp;

  final void Function(String zoneKey) onOpenMultiCardInspector;

  /// 返回按钮：页面注入退出确认（backHomeDialog）。
  final VoidCallback onBack;

  /// 投降按钮：页面注入投降确认（surrenderDialog）。
  final VoidCallback onSurrender;

  /// 设置页入口（通常由页面注入路由跳转 Routes.settings）。
  final void Function(BuildContext context)? openSettings;

  @override
  Widget build(BuildContext context) {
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
              onPressed: onBack,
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
                      lp: lp.opponentLp,
                      lpDelta: lp.opponentLpDelta,
                      lpEventId: lp.opponentLpEventId,
                      isSelf: false,
                      isActiveTurn: !isMyTurn,
                      handCount: board.opponentHand.length,
                      deckCount: board.oppDeck,
                      extraCount: board.oppExtra,
                      graveCount: board.oppGrave,
                      removedCount: board.oppRemoved,
                      onExtraTap: () => onOpenMultiCardInspector('opp_extra'),
                      onGraveTap: () => onOpenMultiCardInspector('opp_grave'),
                      onRemovedTap: () =>
                          onOpenMultiCardInspector('opp_removed'),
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
                      lp: lp.selfLp,
                      lpDelta: lp.selfLpDelta,
                      lpEventId: lp.selfLpEventId,
                      isSelf: true,
                      isActiveTurn: isMyTurn,
                      handCount: board.selfHand.length,
                      deckCount: board.selfDeck,
                      extraCount: board.selfExtra,
                      graveCount: board.selfGrave,
                      removedCount: board.selfRemoved,
                      onExtraTap: () => onOpenMultiCardInspector('self_extra'),
                      onGraveTap: () => onOpenMultiCardInspector('self_grave'),
                      onRemovedTap: () =>
                          onOpenMultiCardInspector('self_removed'),
                    ),
                  ],
                ),
              ),
            ),
            _hudIconButton(
              icon: Icons.settings,
              tooltip: '设置',
              onPressed: () {
                final open = openSettings;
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
              onPressed: onSurrender,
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
