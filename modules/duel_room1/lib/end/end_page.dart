import 'package:biz/widgets/duel_session.dart';
import 'package:biz/duel/duel_end_reason.dart';
import 'dart:async';

import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:duelink/duelink.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../duel_room_exit.dart';
import '../duel_room_layout.dart';
import '../theme/duel_theme.dart';
import '../widgets/arena.dart';
import '../theme/celestial_art.dart';

/// 独立的全屏结算页。
///
/// 仅当服务端下发 MSG_WIN（duelResult 非空）时由决斗页挂载。
/// - 换备阶段（match 局间）按钮为「进入换备阶段」，通过 [onDismissed]
///   通知父页按结果 identity 关闭弹窗；
/// - 其他情况按钮为「返回首页」离房。
/// 新一局 MSG_WIN 产生新结果 map 时，父页自动恢复展示。
/// 结果 [Map] 键：didWin / winPlayer / reason / selfName / opponentName /
/// selfLp / opponentLp，防御性解析缺字段回退默认值。
class DuelResultPage extends ConsumerStatefulWidget {
  final Map<String, Object?> result;
  final VoidCallback? onAction;
  final VoidCallback? onDismissed;
  final VoidCallback? onReplay;

  const DuelResultPage({
    super.key,
    required this.result,
    this.onAction,
    this.onDismissed,
    this.onReplay,
  });

  @override
  ConsumerState<DuelResultPage> createState() => _DuelResultPageState();
}

class _DuelResultPageState extends ConsumerState<DuelResultPage> {
  @override
  Widget build(BuildContext context) {
    // 防御性解析结果字段：深链/热重载/生产端数据漂移可能缺字段，
    // 裸 as 强转会直接 TypeError 崩溃，缺失时回退合理默认值。
    final didWin = widget.result['didWin'] as bool? ?? false;
    final winPlayer = widget.result['winPlayer'] as int?;
    final selfName = widget.result['selfName'] as String? ?? '自己';
    final opponentName = widget.result['opponentName'] as String? ?? '对手';
    final selfLp = widget.result['selfLp'] as int? ?? 0;
    final opponentLp = widget.result['opponentLp'] as int? ?? 0;
    final rawReason = widget.result['reason'];
    final reason = rawReason is int ? rawReason : null;
    // 平局：服务端 MSG_WIN 的 winPlayer 为 PLAYER_NONE（ocgcore=2），
    // 此时 didWin 对双方都是 false，不能按「失败」展示。
    final isDraw = winPlayer != null && winPlayer != 0 && winPlayer != 1;
    // 观战者没有胜负立场（myController 恒为 1，didWin 只是随机的座位
    // 对齐结果），标题/副标题都用中性文案。
    final isDuelist = ref.watch(
      duelRoomProvider.select((s) => s.selfType.isDuelist),
    );
    final accent = isDraw || !isDuelist
        ? DuelTheme.aqua
        : didWin
        ? DuelTheme.gold
        : DuelTheme.rose;
    final caption = isDraw
        ? 'DRAW'
        : !isDuelist
        ? 'DUEL COMPLETE'
        : didWin
        ? 'VICTORY'
        : 'DEFEAT';
    final title = isDraw
        ? '平局'
        : isDuelist
        ? (didWin ? '胜利' : '失败')
        : '决斗结束';
    final subtitle = isDraw
        ? '双方战平'
        : isDuelist
        ? (didWin ? '你赢下了这场决斗' : '这场决斗落败')
        : (didWin ? '$selfName 获胜' : '$opponentName 获胜');
    // match 局间换备阶段（RoomSideDecking）：按钮改「进入换备阶段」关闭
    // 弹窗进入换备（自持 _dismissed）；否则「返回首页」离房。
    final isSideDecking = ref.watch(
      duelRoomProvider.select((s) => s.stage is RoomSideDecking),
    );
    final session = DuelSession.of(context);
    final canRestart =
        !isSideDecking &&
        isDuelist &&
        widget.onReplay != null &&
        session != null &&
        session.server != null;
    final actionLabel = isSideDecking ? '进入换备阶段' : '返回首页';
    final VoidCallback onAction = isSideDecking
        ? widget.onDismissed ?? () {}
        : widget.onAction ??
              () => unawaited(leaveRoomAfterNotJoined(context, ref));
    return Arena(
      child: Builder(
        builder: (context) {
          final short = DuelRoomLayout.of(context).viewport.height < 600;
          return ConstrainedBox(
            key: const ValueKey('duel-result-panel'),
            constraints: const BoxConstraints(maxWidth: 660),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        children: [
                          SizedBox(
                            height: short ? 72 : 124,
                            child: FittedBox(
                              child: _Insignia(
                                color: accent,
                                icon: isDraw
                                    ? Icons.balance_rounded
                                    : !isDuelist || didWin
                                    ? Icons.emoji_events_rounded
                                    : Icons.shield_outlined,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          ArenaHeading(
                            title,
                            caption,
                            color: accent,
                            size: short ? 36 : 52,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            subtitle,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: DuelTheme.textBody,
                              fontSize: 16,
                            ),
                          ),
                          SizedBox(height: short ? 10 : 24),
                          ArenaPanel(
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              children: [
                                _ResultRow(
                                  label: selfName,
                                  value: selfLp,
                                  winner: !isDraw && didWin,
                                ),
                                const Divider(
                                  height: 25,
                                  color: DuelTheme.panelBorder,
                                ),
                                _ResultRow(
                                  label: opponentName,
                                  value: opponentLp,
                                  winner: !isDraw && !didWin,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            '结束原因：${duelEndReason(reason)}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: DuelTheme.textSecondary,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    spacing: 12,
                    children: [
                      if (canRestart)
                        Flexible(
                          child: SizedBox(
                            width: 176,
                            child: ArenaAction(
                              label: '再来一局',
                              icon: Icons.refresh,
                              onPressed: session.restart,
                            ),
                          ),
                        ),
                      if (widget.onReplay != null)
                        Flexible(
                          child: SizedBox(
                            width: 176,
                            child: ArenaAction(
                              key: const ValueKey('duel-result-replay'),
                              label: '看回放',
                              primary: false,
                              icon: Icons.replay_rounded,
                              onPressed: widget.onReplay,
                            ),
                          ),
                        ),
                      Flexible(
                        child: SizedBox(
                          width: canRestart ? 176 : 268,
                          child: ArenaAction(
                            key: const ValueKey('duel-result-action'),
                            label: actionLabel,
                            icon: isSideDecking
                                ? Icons.swap_horiz_rounded
                                : Icons.home_outlined,
                            onPressed: onAction,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Insignia extends StatelessWidget {
  const _Insignia({required this.color, required this.icon});
  final Color color;
  final IconData icon;
  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _Laurel(color),
    child: SizedBox(
      width: 280,
      height: 124,
      child: Icon(
        icon,
        size: 58,
        color: color,
        shadows: [Shadow(color: color.withAlpha(158), blurRadius: 26)],
      ),
    ),
  );
}

class _Laurel extends CustomPainter {
  const _Laurel(this.color);
  final Color color;
  @override
  void paint(Canvas c, Size size) {
    final center = size.center(Offset.zero);
    CelestialArt.dial(c, center, 61, color.withAlpha(190));
    c.drawCircle(center, 40, Paint()..color = DuelTheme.panel);
    for (final sign in [-1.0, 1.0]) {
      c.save();
      c.translate(center.dx, center.dy);
      c.scale(sign, 1);
      final brush = Paint();
      for (int i = 0; i < 5; i++) {
        final y = i * 12.0 - 32;
        final path = Path()
          ..moveTo(65, y + 9)
          ..quadraticBezierTo(86, y, 137 - i * 8, y - 25 + i * 2)
          ..lineTo(119 - i * 8, y - 3 + i * 2)
          ..lineTo(65, y + 15)
          ..close();
        c.drawPath(path, brush..color = color.withAlpha(225 - i * 28));
      }
      CelestialArt.star(c, const Offset(87, -36), 7, brush..color = color);
      c.restore();
    }
  }

  @override
  bool shouldRepaint(_Laurel oldDelegate) => color != oldDelegate.color;
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({
    required this.label,
    required this.value,
    required this.winner,
  });
  final String label;
  final int value;
  final bool winner;
  @override
  Widget build(BuildContext context) {
    final color = winner ? DuelTheme.gold : DuelTheme.textBody;
    return Row(
      children: [
        Icon(
          winner ? Icons.emoji_events_outlined : Icons.person_outline_rounded,
          color: color,
          size: 24,
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 3,
          child: Tooltip(
            message: label,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          flex: 2,
          child: Align(
            alignment: Alignment.centerRight,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'LP $value',
                style: DuelTheme.display.copyWith(
                  color: color,
                  fontSize: 21,
                  letterSpacing: 1,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
