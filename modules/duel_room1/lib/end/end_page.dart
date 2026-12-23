import 'dart:async';

import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:duelink/duelink.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../duel_room_exit.dart';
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
    final actionLabel = isSideDecking ? '进入换备阶段' : '返回首页';
    final VoidCallback onAction = isSideDecking
        ? widget.onDismissed ?? () {}
        : widget.onAction ??
              () => unawaited(leaveRoomAfterNotJoined(context, ref));
    return Arena(
      child: ConstrainedBox(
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
                      _Insignia(
                        color: accent,
                        icon: isDraw
                            ? Icons.balance_rounded
                            : !isDuelist || didWin
                            ? Icons.emoji_events_rounded
                            : Icons.shield_outlined,
                      ),
                      const SizedBox(height: 12),
                      ArenaHeading(title, caption, color: accent, size: 52),
                      const SizedBox(height: 8),
                      Text(
                        subtitle,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: DuelTheme.textBody,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 24),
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
                        '结束原因：${_reasonText(reason)}',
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
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.onReplay != null) ...[
                    SizedBox(
                      width: 176,
                      child: ArenaAction(
                        key: const ValueKey('duel-result-replay'),
                        label: '看回放',
                        icon: Icons.replay_rounded,
                        onPressed: widget.onReplay,
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  SizedBox(
                    width: 268,
                    child: ArenaAction(
                      key: const ValueKey('duel-result-action'),
                      label: actionLabel,
                      icon: isSideDecking
                          ? Icons.swap_horiz_rounded
                          : Icons.home_outlined,
                      onPressed: onAction,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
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

/// MSG_WIN 的 reason 码 → 可读文案。
///
/// 取值来自 ocgcore：基础胜负由处理器产生（processor.cpp：
/// 1=LP 归零、2=卡组抽尽），0 为认输（服务器收到 CTOS_SURRENDER 后下发）；
/// 0x10 起为卡片效果的特殊胜利（ocgcore constant.lua 的 WIN_REASON_*）。
/// duelink 未导出这些常量，这里本地维护，未知值保留原始码兜底。
String _reasonText(int? reason) {
  if (reason == null) return '未知';
  switch (reason) {
    case 0x00:
      return '认输';
    case 0x01:
      return 'LP 归零';
    case 0x02:
      return '卡组抽尽';
    case 0x10:
      return '被封印的艾克佐迪亚';
    case 0x11:
      return '终焉的倒计时';
    case 0x12:
      return '蛇神';
    case 0x13:
      return '光之创造神 哈拉克提';
    case 0x14:
      return '艾克佐迪亚之亡灵';
    case 0x15:
      return '通灵字板';
    case 0x16:
      return '最后一回合';
    case 0x17:
      return '木偶狮子';
    case 0x18:
      return '灾厄狮子';
    case 0x19:
      return 'Jackpot 7';
    case 0x1A:
      return '接力灵魂';
    case 0x1B:
      return '鬼计恶作剧';
    case 0x1C:
      return '幻象螺旋';
    case 0x1D:
      return 'FA 胜利者';
    case 0x1E:
      return '飞天象';
    case 0x1F:
      return '艾克佐迪亚守护者';
    case 0x21:
      return '真正的艾克佐迪亚';
    case 0x22:
      return '最终抽卡';
    case 0x30:
      return '创造奇迹';
    case 0x52:
      return 'No.iC1000  numeronius numeronia';
    case 0x53:
      return '虚无之门';
    case 0x54:
      return '平局决胜';
    case 0x56:
      return '卡组大师';
    case 0x57:
      return '命运抽卡';
    case 0x58:
      return '音乐相扑';
    case 0x59:
      return '暑假作业';
    default:
      return '特殊胜利（代码 $reason）';
  }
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
