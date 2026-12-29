import 'package:biz/widgets/duel_session.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:biz/duel/field/duel_status_provider.dart';
import 'package:biz/duel/field/duel_lp_provider.dart';
import 'package:biz/duel/field/duel_log_provider.dart';
import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/duel/states/duel_room_state.dart';
import 'package:biz/replay/duel_recording.dart';
import 'package:biz/replay/duel_recording_store.dart';
import 'package:biz/route.dart';
import 'package:biz/widgets/card_image.dart';
import 'package:duelink/duelink.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../theme/hud_theme.dart';
import '../widgets/astral_frame.dart';
import '../widgets/duel_backdrop.dart';
import '../widgets/room_layout.dart';
import '../util/duel_room_exit.dart';

/// 两栏或三栏战报，操作始终停靠底部。
class DuelEndPage extends ConsumerStatefulWidget {
  const DuelEndPage({super.key, this.onEnterSideDecking});
  final VoidCallback? onEnterSideDecking;

  @override
  ConsumerState<DuelEndPage> createState() => _DuelEndPageState();
}

class _DuelEndPageState extends ConsumerState<DuelEndPage> {
  Object? _dismissed;

  void _unavailable(String feature) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('当前协议暂不支持$feature')));
  }

  Future<void> _openReplay() async {
    DuelRecording? latest = lastCompletedDuelRecording.value;
    if (latest == null || !latest.finished) {
      final recordings = await ref.read(duelRecordingStoreProvider).list();
      if (!mounted) return;
      for (final item in recordings) {
        if (item.finished) {
          latest = item;
          break;
        }
      }
    }
    if (latest == null) {
      _unavailable('回放：还没有保存好的录像');
      return;
    }
    await context.push(Routes.replay, extra: latest);
  }

  @override
  Widget build(BuildContext context) {
    // 结算页只需要双方状态（胜负/回合数/初始 LP）与战报：
    // 分别订阅 hud 与 log 子 provider，不订阅场地事实。
    final hud = ref.watch(duelStatusProvider);
    final lp = ref.watch(duelLpProvider);
    final logs = ref.watch(duelLogProvider.select((s) => s.logs));
    final result = hud.duelResult;
    if (result == null) {
      return const DuelRoomBackdrop(child: Center(child: Text('正在获取本局结果…')));
    }
    if (identical(_dismissed, result)) {
      return const ColoredBox(color: HudTheme.bgDeep);
    }
    final room = ref.watch(duelRoomProvider);
    final session = DuelSession.of(context);
    final isDuelist = room.selfType.isDuelist;
    final didWin = result['didWin'] as bool? ?? false;
    final winPlayer = result['winPlayer'] as int?;
    final isDraw = winPlayer != null && winPlayer != 0 && winPlayer != 1;
    final selfName =
        result['selfName'] as String? ?? (isDuelist ? '自己' : '玩家 1');
    final opponentName =
        result['opponentName'] as String? ?? (isDuelist ? '对手' : '玩家 2');
    final selfLp = result['selfLp'] as int? ?? 0;
    final opponentLp = result['opponentLp'] as int? ?? 0;
    final reason = result['reason'] as int?;
    final accent = isDraw
        ? HudTheme.textSecondary
        : (didWin ? HudTheme.gold : HudTheme.danger);
    final title = isDraw ? '平局' : (isDuelist ? (didWin ? '胜利' : '失败') : '决斗结束');
    final subtitle = isDraw
        ? '双方战平'
        : isDuelist
        ? (didWin ? '你赢下了这场决斗' : '这场决斗落败')
        : (didWin ? '$selfName 获胜' : '$opponentName 获胜');
    final history = _DuelHistory.from(
      turnCount: hud.turnCount,
      startLp: lp.startLp,
      logs: logs,
      selfName: selfName,
      opponentName: opponentName,
      selfEndLp: selfLp,
      opponentEndLp: opponentLp,
    );
    final isSideDecking = room.stage is RoomSideDecking;

    return DuelRoomBackdrop(
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final layout = RoomLayout.of(box);
            final threeColumns = box.maxWidth >= 920;
            final stats = _StatsPanel(
              turnCount: hud.turnCount,
              startLp: lp.startLp,
              room: room,
              selfLp: selfLp,
              onYdk: () => _unavailable(' YDK 导出'),
            );
            Widget section(Widget child, int flex) => Expanded(
              flex: flex,
              child: AstralFrame(
                color: child is _OutcomePanel ? accent : HudTheme.panelBorder,
                cut: 16,
                child: SingleChildScrollView(
                  primary: false,
                  padding: EdgeInsets.all(layout.dense ? 12 : 22),
                  child: child,
                ),
              ),
            );

            final sections = <Widget>[
              section(
                _OutcomePanel(
                  title: title,
                  subtitle: subtitle,
                  accent: accent,
                  reason: reason,
                  selfName: selfName,
                  opponentName: opponentName,
                  selfLp: selfLp,
                  opponentLp: opponentLp,
                  room: room,
                  startLp: lp.startLp,
                ),
                10,
              ),
              section(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _HistoryPanel(history: history),
                    if (!threeColumns) ...[const Divider(height: 24), stats],
                  ],
                ),
                12,
              ),
              if (threeColumns) section(stats, 9),
            ];
            return Column(
              key: const Key('duel-end-design-canvas'),
              children: [
                _TopBar(
                  room: room,
                  turnCount: hud.turnCount,
                  opponentName: opponentName,
                ),
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: 1500,
                        maxHeight:
                            threeColumns &&
                                history.events.isEmpty &&
                                room.submittedDeck == null
                            ? 380
                            : 500,
                      ),
                      child: Padding(
                        padding: EdgeInsets.all(layout.gap),
                        child: RoomReveal(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: layout.gap,
                            children: sections,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                _BottomBar(
                  isSideDecking: isSideDecking,
                  onReplay: () => unawaited(_openReplay()),
                  onRematch: isSideDecking
                      ? () {
                          setState(() => _dismissed = result);
                          widget.onEnterSideDecking?.call();
                        }
                      : room.selfType.isDuelist && session?.server != null
                      ? session!.restart
                      : null,
                  onLeave: () =>
                      unawaited(leaveRoomAfterNotJoined(context, ref)),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.room,
    required this.turnCount,
    required this.opponentName,
  });
  final DuelRoomState room;
  final int turnCount;
  final String opponentName;

  String get _mode => switch (room.roomOptions?.mode) {
    RoomMode.tag => '房间对战 · 2v2',
    RoomMode.match => '房间对战 · MATCH',
    RoomMode.single => '房间对战 · 1v1',
    null => '房间对战',
  };

  @override
  Widget build(BuildContext context) => Container(
    height: 49,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    decoration: const BoxDecoration(
      color: Color(0xE70B1425),
      border: Border(bottom: BorderSide(color: Color(0xFF16263A))),
    ),
    child: LayoutBuilder(
      builder: (context, box) => Row(
        spacing: 12,
        children: [
          if (box.maxWidth >= 440) _Tag(text: 'RESULT'),
          Expanded(
            child: FittedBox(
              alignment: Alignment.centerLeft,
              fit: BoxFit.scaleDown,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_mode, style: _style(11, const Color(0xFFEAF2FF))),
                  Text(
                    '房间 #${room.roomId ?? '--'} · ${room.roomOptions?.mode == RoomMode.match ? 'BO3' : 'BO1'}',
                    style: _style(8, const Color(0xFF8C9EB6)),
                  ),
                ],
              ),
            ),
          ),
          Text(
            'TURN ${turnCount.toString().padLeft(2, '0')}',
            style: _style(10, HudTheme.gold),
          ),
          if (box.maxWidth >= 520)
            SizedBox(
              width: 128,
              child: Text(
                opponentName,
                textAlign: TextAlign.end,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _style(9, const Color(0xFFB2C1D8)),
              ),
            ),
        ],
      ),
    ),
  );
}

class _OutcomePanel extends StatelessWidget {
  const _OutcomePanel({
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.reason,
    required this.selfName,
    required this.opponentName,
    required this.selfLp,
    required this.opponentLp,

    required this.room,
    required this.startLp,
  });
  final String title, subtitle, selfName, opponentName;
  final Color accent;
  final int? reason;
  final int selfLp, opponentLp, startLp;

  final DuelRoomState room;

  @override
  Widget build(BuildContext context) {
    final deck = room.submittedDeck;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        DuelCrest(
          color: accent,
          size: MediaQuery.sizeOf(context).height < 500 ? 44 : 76,
        ),
        const SizedBox(height: 8),
        Text(
          title,
          style: _style(
            40,
            accent,
            weight: FontWeight.w900,
            family: 'Noto Serif SC',
            height: 1.15,
          ),
        ),
        const SizedBox(height: 4),
        Text(subtitle, style: _style(10, const Color(0xFFC8D2E0))),
        const SizedBox(height: 6),
        Text(
          '结束原因 · ${reason == null ? '未知' : _reasonText(reason!)}',
          style: _style(8, const Color(0xFFAFBDD4)),
        ),
        const SizedBox(height: 16),
        _LpLine(
          label: selfName,
          lp: selfLp,
          startLp: startLp,
          color: HudTheme.cyan,
        ),
        const SizedBox(height: 10),
        _LpLine(
          label: opponentName,
          lp: opponentLp,
          startLp: startLp,
          color: const Color(0xFFE54B68),
        ),
        if (deck != null || room.selectedDeckName != null) ...[
          const Divider(height: 28),
          Text(
            room.selectedDeckName ?? '出战卡组',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _style(11, const Color(0xFFDCE7F7), weight: FontWeight.w600),
          ),
          if (deck != null)
            Text(
              '主卡 ${deck.main.length}  ·  额外 ${deck.extra.length}  ·  副卡 ${deck.side.length}',
              style: _style(9, HudTheme.gold),
            ),
        ],
      ],
    );
  }
}

class _LpLine extends StatelessWidget {
  const _LpLine({
    required this.label,
    required this.lp,
    required this.startLp,
    required this.color,
  });
  final String label;
  final int lp, startLp;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _style(9, const Color(0xFFBDC8D8)),
            ),
          ),
          Text('LP $lp', style: _style(9, color, weight: FontWeight.w700)),
        ],
      ),
      const SizedBox(height: 5),
      Stack(
        children: [
          Container(height: 2, color: const Color(0xFF1A2939)),
          FractionallySizedBox(
            widthFactor: (lp / math.max(1, startLp)).clamp(0, 1),
            child: Container(height: 2, color: color),
          ),
        ],
      ),
    ],
  );
}

class _HistoryPanel extends StatelessWidget {
  const _HistoryPanel({required this.history});
  final _DuelHistory history;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'LP 变化',
        style: _style(9, const Color(0xFFD8E0EC), weight: FontWeight.w600),
      ),
      const SizedBox(height: 5),
      SizedBox(
        height: (MediaQuery.sizeOf(context).height * .23).clamp(104.0, 248.0),
        width: double.infinity,
        child: CustomPaint(
          key: const Key('lp-step-chart'),
          painter: _LpChartPainter(history),
        ),
      ),
      const SizedBox(height: 8),
      _label('关键回合'),
      const SizedBox(height: 4),
      if (history.events.isEmpty)
        Text('暂无可用历史记录', style: _style(8, const Color(0xFF718096)))
      else
        ...history.events.map(
          (event) => Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 38,
                  child: Text(
                    'T${event.turn.toString().padLeft(2, '0')}',
                    style: _style(8, HudTheme.cyan, weight: FontWeight.w700),
                  ),
                ),
                Expanded(
                  child: Text(
                    event.text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: _style(8, const Color(0xFFB6C1D1), height: 1.25),
                  ),
                ),
              ],
            ),
          ),
        ),
    ],
  );
}

class _StatsPanel extends StatelessWidget {
  const _StatsPanel({
    required this.turnCount,
    required this.startLp,
    required this.room,
    required this.selfLp,
    required this.onYdk,
  });
  final int turnCount;
  final int startLp;
  final DuelRoomState room;
  final int selfLp;
  final VoidCallback onYdk;

  @override
  Widget build(BuildContext context) {
    final deck = room.submittedDeck;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _Stat('TURNS', turnCount.toString().padLeft(2, '0')),
            const SizedBox(width: 12),
            _Stat('LP', '$selfLp'),
          ],
        ),
        const SizedBox(height: 15),
        Row(
          children: [
            _Stat('LP 减少', '${math.max(0, startLp - selfLp)}', gold: true),
            const SizedBox(width: 12),
            _Stat(
              '主 / 额外',
              deck == null
                  ? '-- / --'
                  : '${deck.main.length} / ${deck.extra.length}',
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: Text(
                '卡组快照 · 终局',
                style: _style(9, const Color(0xFFB7C2D2)),
              ),
            ),
            TextButton(
              onPressed: deck == null ? null : onYdk,
              child: Text(
                '导出 YDK',
                style: _style(
                  9,
                  deck == null ? HudTheme.textSecondary : HudTheme.cyan,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        if (deck != null && deck.main.isNotEmpty)
          Row(
            spacing: 6,
            children: [
              for (final card in deck.main.take(5))
                Expanded(
                  child: AspectRatio(
                    aspectRatio: 59 / 86,
                    child: CardImage(code: card, fit: BoxFit.cover),
                  ),
                ),
            ],
          ),
        const SizedBox(height: 10),
        Text(
          deck == null
              ? '卡表快照不可用'
              : '卡表快照 · ${deck.main.length} / ${deck.extra.length} / ${deck.side.length}',
          style: _style(
            8,
            deck == null ? HudTheme.textSecondary : HudTheme.heal,
          ),
        ),
        const SizedBox(height: 9),
        const Divider(height: 1, color: Color(0xFF253649)),
        const SizedBox(height: 8),
        _label('比分'),
        Text(
          room.matchGamesPlayed > 0
              ? room.matchScoreLabel.replaceAll(' : ', ' – ')
              : '0 – 0',
          style: _style(18, HudTheme.gold),
        ),
        if (room.isMatchOver) Text('本场已结束', style: _style(8, HudTheme.gold)),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, {this.gold = false});
  final String label, value;
  final bool gold;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 72,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label(label),
        const SizedBox(height: 3),
        Text(
          value,
          style: _style(
            18,
            gold ? HudTheme.gold : const Color(0xFF909BAD),
            weight: FontWeight.w300,
          ),
        ),
      ],
    ),
  );
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.isSideDecking,
    required this.onReplay,
    required this.onRematch,
    required this.onLeave,
  });
  final bool isSideDecking;
  final VoidCallback onReplay, onLeave;
  final VoidCallback? onRematch;

  @override
  Widget build(BuildContext context) => Container(
    height: 56,
    padding: const EdgeInsets.fromLTRB(16, 5, 16, 4),
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: Color(0xFF26384B))),
      color: Color(0xFF060B13),
    ),
    child: LayoutBuilder(
      builder: (context, box) => Row(
        spacing: 8,
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Flexible(child: _FooterButton('看回放', onReplay, 96)),
          if (onRematch != null)
            Flexible(
              flex: 2,
              child: _FooterButton(
                isSideDecking ? '进入换备阶段' : '再来一局',
                onRematch!,
                142,
                primary: true,
              ),
            ),
          Flexible(child: _FooterButton('返回大厅', onLeave, 96)),
        ],
      ),
    ),
  );
}

class _FooterButton extends StatelessWidget {
  const _FooterButton(
    this.label,
    this.onTap,
    this.width, {
    this.primary = false,
  });
  final String label;
  final VoidCallback onTap;
  final double width;
  final bool primary;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: 44,
    child: Material(
      color: primary ? HudTheme.gold : Colors.transparent,
      shape: const BeveledRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(8)),
        side: BorderSide(color: Color(0xFF35506B)),
      ),
      child: InkWell(
        onTap: onTap,
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: _style(
                11,
                primary ? const Color(0xFF001018) : const Color(0xFF9BA7B9),
                weight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Tag extends StatelessWidget {
  const _Tag({required this.text});
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    decoration: BoxDecoration(border: Border.all(color: HudTheme.cyan)),
    child: Text(
      text,
      style: _style(8, HudTheme.cyan, weight: FontWeight.w700, spacing: 2.5),
    ),
  );
}

class _DuelHistory {
  const _DuelHistory(
    this.turns,
    this.selfLp,
    this.opponentLp,
    this.events,
    this.startLp,
  );
  final List<int> turns, selfLp, opponentLp;
  final List<_TurnEvent> events;
  final int startLp;

  factory _DuelHistory.from({
    required int turnCount,
    required int startLp,
    required List<String> logs,
    required String selfName,
    required String opponentName,
    required int selfEndLp,
    required int opponentEndLp,
  }) {
    final maxTurn = math.max(1, turnCount);
    var turn = 0;
    var own = startLp;
    var other = startLp;
    final turns = <int>[0], ownValues = <int>[own], otherValues = <int>[other];
    final events = <_TurnEvent>[];
    final amount = RegExp(r'(\d+) 点');
    void addPoint() {
      turns.add(turn.clamp(0, maxTurn));
      ownValues.add(own);
      otherValues.add(other);
    }

    for (final log in logs) {
      if (log.contains('的回合。')) {
        turn = math.min(maxTurn, turn + 1);
        addPoint();
        continue;
      }
      final match = amount.firstMatch(log);
      final value = match == null ? null : int.tryParse(match.group(1)!);
      final isOwn = log.contains('《$selfName》');
      final isOther = log.contains('《$opponentName》');
      if (value != null && (isOwn || isOther)) {
        final delta = log.contains('回复') ? value : -value;
        if (isOwn) own = math.max(0, own + delta);
        if (isOther) other = math.max(0, other + delta);
        addPoint();
      }
      if (_keyLog(log)) events.add(_TurnEvent(math.max(1, turn), log));
    }
    if (turns.length == 1 ||
        turns.last != maxTurn ||
        ownValues.last != selfEndLp ||
        otherValues.last != opponentEndLp) {
      turns.add(maxTurn);
      ownValues.add(selfEndLp);
      otherValues.add(opponentEndLp);
    }
    return _DuelHistory(
      turns,
      ownValues,
      otherValues,
      events.reversed.take(4).toList().reversed.toList(),
      math.max(1, startLp),
    );
  }

  static bool _keyLog(String log) =>
      ['攻击', '伤害', '回复', '支付', '召唤', '连锁'].any(log.contains);
}

class _TurnEvent {
  const _TurnEvent(this.turn, this.text);
  final int turn;
  final String text;
}

class _LpChartPainter extends CustomPainter {
  const _LpChartPainter(this.history);
  final _DuelHistory history;
  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = const Color(0xFF172B3E)
      ..strokeWidth = 1;
    for (var i = 0; i < 3; i++) {
      final y = 12 + (size.height - 30) * (i + 1) / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final maxTurn = math.max(1, history.turns.fold<int>(1, math.max));
    _series(canvas, size, history.selfLp, HudTheme.cyan, maxTurn);
    _series(canvas, size, history.opponentLp, const Color(0xFFE54B68), maxTurn);
  }

  void _series(
    Canvas canvas,
    Size size,
    List<int> values,
    Color color,
    int maxTurn,
  ) {
    final path = Path();
    double x(int i) => history.turns[i] / maxTurn * size.width;
    double y(int value) =>
        12 + (1 - (value / history.startLp).clamp(0, 1)) * (size.height - 30);
    path.moveTo(x(0), y(values[0]));
    for (var i = 1; i < values.length; i++) {
      path.lineTo(x(i), y(values[i - 1]));
      path.lineTo(x(i), y(values[i]));
    }
    final area = Path.from(path)
      ..lineTo(x(values.length - 1), size.height - 12)
      ..lineTo(x(0), size.height - 12)
      ..close();
    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: .18), color.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawCircle(
      Offset(x(values.length - 1), y(values.last)),
      3,
      Paint()..color = color,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _LpChartPainter oldDelegate) =>
      oldDelegate.history != history;
}

Widget _label(String text) => Text(
  text,
  style: _style(
    8,
    const Color(0xFF6F7B8F),
    weight: FontWeight.w600,
    spacing: 1.3,
  ),
);

TextStyle _style(
  double size,
  Color color, {
  FontWeight weight = FontWeight.w400,
  String? family,
  double? height,
  double spacing = 0,
}) => TextStyle(
  color: color,
  fontSize: size < 12 ? size + 3 : size,
  fontWeight: weight,
  fontFamily: family,
  height: height,
  letterSpacing: spacing,
  decoration: TextDecoration.none,
);

String _reasonText(int reason) => switch (reason) {
  0x00 => '认输',
  0x01 => 'LP 归零',
  0x02 => '卡组抽尽',
  0x10 => '被封印的艾克佐迪亚',
  0x11 => '终焉的倒计时',
  0x12 => '蛇神',
  0x13 => '光之创造神 哈拉克提',
  0x14 => '艾克佐迪亚之亡灵',
  0x15 => '通灵字板',
  0x16 => '最后一回合',
  0x17 => '木偶狮子',
  0x18 => '灾厄狮子',
  0x19 => 'Jackpot 7',
  0x1A => '接力灵魂',
  0x1B => '鬼计恶作剧',
  0x1C => '幻象螺旋',
  0x1D => 'FA 胜利者',
  0x1E => '飞天象',
  0x1F => '艾克佐迪亚守护者',
  0x21 => '真正的艾克佐迪亚',
  0x22 => '最终抽卡',
  0x30 => '创造奇迹',
  0x52 => 'No.iC1000 numeronius numeronia',
  0x53 => '虚无之门',
  0x54 => '平局决胜',
  0x56 => '卡组大师',
  0x57 => '命运抽卡',
  0x58 => '音乐相扑',
  0x59 => '暑假作业',
  _ => '特殊胜利（代码 $reason）',
};
