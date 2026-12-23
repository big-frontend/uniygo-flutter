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
import 'package:duelink/duelink.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../theme/hud_theme.dart';
import '../util/duel_room_exit.dart';

/// 844×434 横屏设计坐标；整个画布按可用空间等比缩放。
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
    if (result == null || identical(_dismissed, result)) {
      return const ColoredBox(color: HudTheme.bgDeep);
    }
    final room = ref.watch(duelRoomProvider);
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
        : (didWin ? HudTheme.gold : HudTheme.cyan);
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

    return ColoredBox(
      color: HudTheme.bgDeep,
      child: SizedBox.expand(
        child: FittedBox(
          fit: BoxFit.fill,
          child: SizedBox(
            key: const Key('duel-end-design-canvas'),
            width: 844,
            height: 434,
            child: ColoredBox(
              color: const Color(0xFF05070F),
              child: Column(
                children: [
                  _TopBar(
                    room: room,
                    turnCount: hud.turnCount,
                    opponentName: opponentName,
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            width: 270,
                            child: _OutcomePanel(
                              title: title,
                              subtitle: subtitle,
                              accent: accent,
                              reason: reason,
                              selfName: selfName,
                              opponentName: opponentName,
                              selfLp: selfLp,
                              opponentLp: opponentLp,
                              didWin: didWin,
                              room: room,
                              startLp: lp.startLp,
                            ),
                          ),
                          const SizedBox(width: 30),
                          SizedBox(
                            width: 270,
                            child: _HistoryPanel(history: history),
                          ),
                          const SizedBox(width: 30),
                          Expanded(
                            child: _StatsPanel(
                              turnCount: hud.turnCount,
                              startLp: lp.startLp,
                              room: room,
                              selfLp: selfLp,
                              onYdk: () => _unavailable(' YDK 导出'),
                            ),
                          ),
                        ],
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
                        : () => _unavailable('再战'),
                    onLeave: () =>
                        unawaited(leaveRoomAfterNotJoined(context, ref)),
                  ),
                ],
              ),
            ),
          ),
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
      color: Color(0xFF070D16),
      border: Border(bottom: BorderSide(color: Color(0xFF16263A))),
    ),
    child: Row(
      children: [
        _Tag(text: 'RESULT'),
        const SizedBox(width: 12),
        Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_mode, style: _style(11, const Color(0xFFEAF2FF))),
            Text(
              '房间 #${room.roomId ?? '--'} · ${room.roomOptions?.mode == RoomMode.match ? 'BO3' : 'BO1'}',
              style: _style(8, const Color(0xFF6F7A8C)),
            ),
          ],
        ),
        const Spacer(),
        Text('用时 --:--', style: _style(9, const Color(0xFF8A93A7))),
        const SizedBox(width: 20),
        Text(
          'TURN ${turnCount.toString().padLeft(2, '0')}',
          style: _style(9, const Color(0xFF8A93A7)),
        ),
        const SizedBox(width: 34),
        SizedBox(
          width: 128,
          child: Text(
            '对手 $opponentName',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _style(9, const Color(0xFF8A93A7)),
          ),
        ),
      ],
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
    required this.didWin,
    required this.room,
    required this.startLp,
  });
  final String title, subtitle, selfName, opponentName;
  final Color accent;
  final int? reason;
  final int selfLp, opponentLp, startLp;
  final bool didWin;
  final DuelRoomState room;

  @override
  Widget build(BuildContext context) {
    final deck = room.submittedDeck;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label('OUTCOME'),
        const SizedBox(height: 3),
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
          style: _style(8, const Color(0xFF727D90)),
        ),
        const SizedBox(height: 16),
        _LpLine(
          label: selfName,
          lp: selfLp,
          startLp: startLp,
          color: didWin ? accent : const Color(0xFFCED7E6),
          player: 0,
        ),
        const SizedBox(height: 10),
        _LpLine(
          label: opponentName,
          lp: opponentLp,
          startLp: startLp,
          color: didWin ? const Color(0xFF788499) : accent,
          player: 1,
        ),
        const SizedBox(height: 22),
        _label('出战卡组'),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: Text(
                room.selectedDeckName ?? '未记录卡组名称',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _style(
                  11,
                  const Color(0xFFDCE7F7),
                  weight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              deck == null
                  ? '--/--/--'
                  : '${deck.main.length}/${deck.extra.length}/${deck.side.length}',
              style: _style(9, HudTheme.gold, weight: FontWeight.w700),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          deck == null
              ? 'MAIN -- · EXTRA -- · SIDE --'
              : 'MAIN ${deck.main.length} · EXTRA ${deck.extra.length} · SIDE ${deck.side.length}',
          style: _style(8, const Color(0xFF707C90)),
        ),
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
    required this.player,
  });
  final String label;
  final int lp, startLp, player;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              '$label  玩家 $player',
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
        'LP 曲线 · 每回合边界采样（台阶形）',
        style: _style(9, const Color(0xFFD8E0EC), weight: FontWeight.w600),
      ),
      const SizedBox(height: 5),
      SizedBox(
        height: 174,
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
            const SizedBox(width: 35),
            const _Stat('TIME', '--:--'),
          ],
        ),
        const SizedBox(height: 15),
        Row(
          children: [
            _Stat('TAKEN', '${math.max(0, startLp - selfLp)}', gold: true),
            const SizedBox(width: 35),
            _Stat(
              'SEEN',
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
            GestureDetector(
              onTap: onYdk,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Text('导出 YDK', style: _style(8, HudTheme.cyan)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: List.generate(
            5,
            (i) => Expanded(
              child: Container(
                height: 42,
                margin: EdgeInsets.only(right: i == 4 ? 0 : 6),
                decoration: BoxDecoration(
                  color: const Color(0xFF11283A),
                  border: Border.all(color: const Color(0xFF203D53)),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          deck == null
              ? '卡表快照不可用'
              : '卡表快照 · ${deck.main.length} / ${deck.extra.length} / ${deck.side.length}',
          style: _style(8, const Color(0xFF3DDFA8)),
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
  final VoidCallback onReplay, onRematch, onLeave;

  @override
  Widget build(BuildContext context) => Container(
    height: 36,
    padding: const EdgeInsets.fromLTRB(16, 5, 16, 4),
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: Color(0xFF26384B))),
      color: Color(0xFF060B13),
    ),
    child: Row(
      children: [
        Expanded(
          child: Text(
            '复盘仅存本机内存：断线重连或换设备即丢失；导出 YDK 只含卡组，不含对局记录。',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _style(8, const Color(0xFF59667A)),
          ),
        ),
        _FooterButton('看回放', onReplay, 82),
        const SizedBox(width: 8),
        _FooterButton(
          isSideDecking ? '进入换备阶段' : '再战一局',
          onRematch,
          isSideDecking ? 112 : 92,
          primary: true,
        ),
        const SizedBox(width: 8),
        _FooterButton('返回大厅', onLeave, 88),
      ],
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
    height: 26,
    child: Material(
      color: primary ? HudTheme.cyan : Colors.transparent,
      shape: const RoundedRectangleBorder(
        side: BorderSide(color: Color(0xFF35506B)),
      ),
      child: InkWell(
        onTap: onTap,
        child: Center(
          child: Text(
            label,
            style: _style(
              9,
              primary ? const Color(0xFF001018) : const Color(0xFF9BA7B9),
              weight: FontWeight.w600,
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
      final y = 35.0 + i * 57;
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
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..strokeWidth = 1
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
  fontSize: size,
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
