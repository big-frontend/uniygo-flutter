import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/duel/states/duel_room_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:resource_data/card_info.dart';

import '../theme/duel_theme.dart';
import '../widgets/arena.dart';
import 'widgets/siding_card_grid.dart';

/// ⑦ 换备页。
class SideDeckingPage extends ConsumerStatefulWidget {
  const SideDeckingPage({super.key});

  @override
  ConsumerState<SideDeckingPage> createState() => _SideDeckingPageState();
}

class _SideDeckingPageState extends ConsumerState<SideDeckingPage> {
  bool _submitting = false;

  Future<void> _confirm() async {
    if (_submitting) return;
    setState(() => _submitting = true);
    String? error;
    try {
      error = await ref.read(duelRoomProvider.notifier).confirmSiding();
    } catch (e) {
      error = '换备提交失败: $e';
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
    if (error != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final room = ref.watch(duelRoomProvider);
    final notifier = ref.read(duelRoomProvider.notifier);
    return Arena(
      child: LayoutBuilder(
        builder: (context, outer) {
          final inset = outer.maxHeight < 540 ? 8.0 : 18.0;
          return Padding(
            padding: EdgeInsets.all(inset),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1540),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final short = constraints.maxHeight < 510;
                  final gap = short ? 6.0 : 12.0;
                  final deck = room.sidingSubmitted
                      ? room.sidingSnapshot ?? room.sidingDeck
                      : room.sidingDeck;
                  final baseline = room.sidingBaseline;
                  final editing =
                      room.selfType.isDuelist &&
                      deck != null &&
                      baseline != null;
                  return Column(
                    children: [
                      _MatchHeader(room: room, short: short),
                      SizedBox(height: gap),
                      if (editing) ...[
                        Expanded(
                          child: _zones(
                            room,
                            notifier,
                            deck,
                            baseline,
                            width,
                            gap,
                            short,
                          ),
                        ),
                        SizedBox(height: gap),
                        _footer(room, notifier, width),
                      ] else
                        Expanded(
                          child: Center(
                            child: SingleChildScrollView(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.style_outlined,
                                    size: 46,
                                    color: DuelTheme.gold,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    !room.selfType.isDuelist
                                        ? '决斗者换备中…'
                                        : room.sidingInitFailed
                                        ? '换备数据初始化失败'
                                        : '正在准备换备数据…',
                                    style: const TextStyle(
                                      color: DuelTheme.textBody,
                                      fontSize: 16,
                                    ),
                                  ),
                                  if (room.selfType.isDuelist &&
                                      room.sidingInitFailed)
                                    TextButton(
                                      onPressed: notifier.retrySidingInit,
                                      child: const Text('重试'),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _zones(
    DuelRoomState room,
    DuelRoomNotifier notifier,
    ResolvedDeck deck,
    ResolvedDeck baseline,
    double width,
    double gap,
    bool short,
  ) {
    Widget zone(SidingZone zone, List<CardInfo> cards, int target) =>
        SidingCardGrid(
          key: ValueKey(zone),
          zone: zone,
          cards: cards,
          target: target,
          onMove: _submitting || room.sidingSubmitted
              ? null
              : notifier.moveSidingCard,
        );
    final main = zone(SidingZone.main, deck.main, baseline.main.length);
    final extra = zone(SidingZone.extra, deck.extra, baseline.extra.length);
    final side = zone(SidingZone.side, deck.side, baseline.side.length);
    if (width < 510) {
      return Column(
        children: [
          Expanded(flex: 3, child: main),
          SizedBox(height: gap),
          Expanded(flex: 2, child: extra),
          SizedBox(height: gap),
          Expanded(flex: 2, child: side),
        ],
      );
    }
    if (short || width < 870) {
      return Row(
        children: [
          Expanded(flex: 2, child: main),
          SizedBox(width: gap),
          Expanded(child: extra),
          SizedBox(width: gap),
          Expanded(child: side),
        ],
      );
    }
    return Row(
      children: [
        Expanded(
          flex: 7,
          child: Column(
            children: [
              Expanded(flex: 7, child: main),
              SizedBox(height: gap),
              Expanded(flex: 3, child: extra),
            ],
          ),
        ),
        SizedBox(width: gap),
        Expanded(flex: 3, child: side),
      ],
    );
  }

  Widget _footer(DuelRoomState room, DuelRoomNotifier notifier, double width) {
    final valid = room.isSidingCountsValid;
    final submitted = room.sidingSubmitted;
    final swaps = room.sidingSwapList;
    final count = swaps.inCards.fold<int>(0, (n, c) => n + c.count);
    final label = submitted
        ? room.isOpponentReady
              ? room.sidingAccepted
                    ? '双方已准备，等待下一局'
                    : '对手已准备，等待提交确认'
              : '换备完成，等待对手'
        : !valid
        ? '请恢复各区原有张数'
        : count > 0
        ? '已更换 $count 张卡'
        : '各区数量已匹配';
    final media = MediaQuery.of(context);
    final tools = media.size.width - media.viewPadding.horizontal < 780
        ? 56.0
        : 104.0;
    final narrow = width < 510;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: narrow ? 12 : 14,
                  fontWeight: FontWeight.bold,
                  color: valid ? DuelTheme.ready : DuelTheme.warning,
                ),
              ),
              if (!narrow && !submitted)
                const Text(
                  '点击卡片换区，长按或右键查看详情',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: DuelTheme.textSecondary,
                  ),
                ),
            ],
          ),
        ),
        if (!submitted)
          IconButton(
            onPressed: _submitting ? null : notifier.resetSiding,
            tooltip: '重置',
            icon: const Icon(Icons.restart_alt, color: DuelTheme.textBody),
          ),
        if (!room.sidingAccepted)
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: narrow ? width * .39 : 220),
            child: ArenaAction(
              key: const ValueKey('side-decking-confirm'),
              label: submitted
                  ? '重置并重新换备'
                  : _submitting
                  ? '提交中…'
                  : '确认换备',
              primary: !submitted,
              icon: submitted ? Icons.restart_alt : Icons.check_rounded,
              onPressed: submitted
                  ? notifier.resetSiding
                  : valid && !_submitting
                  ? _confirm
                  : null,
            ),
          )
        else
          const Icon(Icons.verified_rounded, color: DuelTheme.ready, size: 36),
        SizedBox(width: tools, height: 50),
      ],
    );
  }
}

/// 只显示本局收到的准备信号。未广播时不给对手推断一个状态。
class _MatchHeader extends StatelessWidget {
  const _MatchHeader({required this.room, required this.short});
  final DuelRoomState room;
  final bool short;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final compact = box.maxWidth < 850;
      final narrow = box.maxWidth < 510;
      final duelist = room.selfType.isDuelist;
      final left = duelist ? room.selfType.slot : 0;
      final right = left ^ 1;
      Widget player(int slot, bool self) {
        final user = room.players.where((p) => p.pos == slot).firstOrNull;
        final ready = self ? room.sidingAccepted : user?.ready == true;
        final label = ready
            ? '已准备'
            : self
            ? room.sidingSubmitted
                  ? '已提交'
                  : '换备中'
            : '待确认';
        final accent = slot == left ? DuelTheme.aqua : DuelTheme.rose;
        final color = ready ? DuelTheme.ready : DuelTheme.textBody;
        final role = !duelist
            ? 'P${slot + 1}'
            : self
            ? '我方'
            : '对手';
        return Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 8 : 16,
            vertical: short ? 7 : 10,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: accent.withValues(alpha: .32)),
            gradient: LinearGradient(
              colors: [accent.withValues(alpha: .16), DuelTheme.panel],
            ),
          ),
          child: Row(
            children: [
              if (!compact) ...[
                Icon(Icons.shield_outlined, size: 20, color: accent),
                const SizedBox(width: 8),
              ],
              Text(
                role,
                style: TextStyle(
                  color: accent,
                  fontWeight: FontWeight.w700,
                  fontSize: compact ? 12 : 14,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  narrow ? '' : user?.name ?? '',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: DuelTheme.ivory,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Tooltip(
                message: !ready && !self ? '尚未收到服务器的准备通知' : label,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      ready
                          ? Icons.check_circle_rounded
                          : Icons.schedule_rounded,
                      color: color,
                      size: 16,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      label,
                      style: TextStyle(
                        color: color,
                        fontSize: compact ? 12 : 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      }

      final players = Row(
        children: [
          Expanded(child: player(left, duelist)),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: compact ? 9 : 22),
            child: Text(
              duelist ? room.matchScoreLabel : 'VS',
              style: DuelTheme.display.copyWith(fontSize: compact ? 16 : 22),
            ),
          ),
          Expanded(child: player(right, false)),
        ],
      );
      final title = Text(
        '局间换备',
        style: DuelTheme.display.copyWith(fontSize: compact ? 18 : 25),
      );
      if (narrow) {
        return Column(
          children: [
            SizedBox(height: 46, child: Center(child: title)),
            players,
          ],
        );
      }
      return Padding(
        padding: const EdgeInsets.only(left: 52),
        child: SizedBox(
          height: short ? 46 : 60,
          child: Row(
            children: [
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!short) const Text('SIDE DECK', style: DuelTheme.caption),
                  title,
                ],
              ),
              SizedBox(width: compact ? 12 : 32),
              Expanded(child: players),
            ],
          ),
        ),
      );
    },
  );
}
