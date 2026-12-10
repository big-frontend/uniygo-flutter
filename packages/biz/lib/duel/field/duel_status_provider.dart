import 'dart:async';

import 'package:applog/console.dart' as console;

import 'package:duelink/duelink.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'duel_board_provider.dart';
import 'duel_log_provider.dart';
import '../states/duel_status_state.dart';

part 'duel_status_provider.g.dart';

// ──────────────────────────────────────────
// Notifier：只写 DuelStatusState
// ──────────────────────────────────────────

/// 双方状态（LP/阶段/计时/胜负）的 Notifier。
///
/// 拆分自原 `DuelFieldNotifier`：只写 hud 字段；需要我方引擎编号
/// （board 字段）时按 read 取，跨 provider 的复合消息交给
/// `DuelFieldOrchestrator` 编排。战报统一经 board.addLog 落盘。
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。
@Riverpod(keepAlive: true)
class DuelStatusNotifier extends _$DuelStatusNotifier {
  Timer? _timeLimitTimer;

  /// 战报另立 provider：本类只做转发。
  DuelLogNotifier get _log => ref.read(duelLogProvider.notifier);
  bool _disposed = false;

  @override
  DuelStatusState build() {
    ref.onDispose(() => _disposed = true);
    return const DuelStatusState();
  }

  /// 我方引擎玩家编号（board 字段）：只读取用，不登记依赖。
  int get _myController => ref.read(duelBoardProvider).myController;

  /// 战报归属 board（duelLogs 是 board 字段），这里只做调用转发。
  DuelBoardNotifier get _board => ref.read(duelBoardProvider.notifier);

  /// 同步房间玩家列表，供日志文案与玩家名解析。
  void syncPlayers(List<PlayerInfo> players) {
    state = state.copyWith(players: players);
  }

  // ──────────────────────────────────────────
  // 开局 / 回合 / 等待
  // ──────────────────────────────────────────

  /// MSG_START 的 hud 部分：双方 LP、初始 LP 基准、回合计数与残留清空。
  ///
  /// myController / 卡组数量 / 场地清空属 board，由编排层另行写入。
  void applyStart(MsgStart msg) {
    final isPlayer0 = msg.isPlayer0;
    state = state.copyWith(
      selfLp: isPlayer0 ? msg.life1 : msg.life2,
      opponentLp: isPlayer0 ? msg.life2 : msg.life1,
      // 初始 LP 是 LP 条的满格基准：取双方最大值兜底（标准规则双方相等）。
      startLp: msg.life1 > msg.life2 ? msg.life1 : msg.life2,
      turnCount: 1,
      // Match 局间重开：清掉上一局残留的胜负结果与阶段/回合玩家
      // （MSG_NEW_TURN / MSG_NEW_PHASE 随后即会刷新）。
      duelResult: null,
      phase: DuelPhase.idle,
      currentPlayer: 0,
      waitingForOpponent: false,
    );
  }

  void handleNewTurn(dynamic data) {
    final msg = data as MsgNewTurn;
    state = state.copyWith(
      currentPlayer: msg.player,
      turnCount: state.turnCount + 1,
      // 新回合是对方的就是在等他；自己的回合先清掉上一段等待，
      // 之后真有对手响应会再收到 MSG_WAITING。
      waitingForOpponent: msg.player != _myController,
    );
    _log.addLog('的回合。', player: msg.player);
  }

  void handleWaiting(MsgWait msg) {
    state = state.copyWith(waitingForOpponent: true);
    _log.addLog('等待对手操作。');
  }

  /// 自己的选择窗口打开时调用：本机已有作答权，不再显示等待对手。
  void clearWaitingForOpponent() {
    if (!state.waitingForOpponent) return;
    state = state.copyWith(waitingForOpponent: false);
  }

  // ──────────────────────────────────────────
  // LP
  // ──────────────────────────────────────────

  void handleDamage(dynamic data) {
    final msg = data as MsgDamage;
    _applyLpChange(msg.player, -msg.value);
    _pushLpChange(msg.player, -msg.value, LpChangeKind.damage);
    _log.addLog('受到 ${msg.value} 点伤害。', player: msg.player);
  }

  void handleRecover(dynamic data) {
    final msg = data as MsgRecover;
    _applyLpChange(msg.player, msg.value);
    _pushLpChange(msg.player, msg.value, LpChangeKind.recover);
    _log.addLog('回复了 ${msg.value} 点生命值。', player: msg.player);
  }

  void handleLpUpdate(dynamic data) {
    final msg = data as MsgLpUpdate;
    final isSelf = msg.player == _myController;
    final oldLp = isSelf ? state.selfLp : state.opponentLp;
    final delta = msg.newLp - oldLp;
    // 差值为 0 的 LP_UPDATE（刷新同步）不产生事件，避免无效 toast。
    if (delta != 0) {
      _pushLpChange(msg.player, delta, LpChangeKind.set);
    }
    if (isSelf) {
      state = state.copyWith(
        selfLp: msg.newLp,
        selfLpDelta: delta,
        selfLpEventId: state.selfLpEventId + 1,
      );
    } else {
      state = state.copyWith(
        opponentLp: msg.newLp,
        opponentLpDelta: delta,
        opponentLpEventId: state.opponentLpEventId + 1,
      );
    }
    console.log(
      'MSG_LP_UPDATE: player=${msg.player} old=$oldLp new=${msg.newLp} delta=$delta',
    );
  }

  void handlePayLife(dynamic data) {
    final msg = data as MsgPayLpCost;
    _applyLpChange(msg.player, -msg.value);
    _pushLpChange(msg.player, -msg.value, LpChangeKind.pay);
    _log.addLog('支付了 ${msg.value} 点生命值。', player: msg.player);
  }

  /// MSG_RELOAD_FIELD 的 LP 部分：整包快照直接覆盖，不产生 LP 变动事件
  /// （那是「刷新同步」而非实际增减，弹 toast 会误导）。
  void applyReloadLp({int? selfLp, int? opponentLp}) {
    state = state.copyWith(
      selfLp: selfLp ?? state.selfLp,
      opponentLp: opponentLp ?? state.opponentLp,
    );
  }

  /// 推入一条 LP 变动事件：tick 自增 + 记录最新一条，供表现层按
  /// tick diff 消费（锚定 toast）。
  void _pushLpChange(int player, int delta, LpChangeKind kind) {
    state = state.copyWith(
      lpChangeEvent: LpChangeEvent(player: player, delta: delta, kind: kind),
      lpChangeTick: state.lpChangeTick + 1,
    );
  }

  void _applyLpChange(int player, int delta) {
    if (player == _myController) {
      state = state.copyWith(
        selfLp: state.selfLp + delta,
        selfLpDelta: delta,
        selfLpEventId: state.selfLpEventId + 1,
      );
      return;
    }
    state = state.copyWith(
      opponentLp: state.opponentLp + delta,
      opponentLpDelta: delta,
      opponentLpEventId: state.opponentLpEventId + 1,
    );
  }

  // ──────────────────────────────────────────
  // 阶段 / 计时 / 胜负
  // ──────────────────────────────────────────

  /// onDuelPhaseMessage 流驱动：更新阶段并按需记战报。
  ///
  /// 阶段合法性（enableBp/enableM2/enableEp）只由服务端下发的
  /// MSG_SELECT_IDLE_CMD / MSG_SELECT_BATTLE_CMD 驱动，这里不做本地推断。
  void setPhaseFromStream(DuelPhase phase, String? phaseName) {
    state = state.copyWith(phase: phase);
    if (phaseName?.isNotEmpty == true) _log.addLog('$phaseName 开始。');
  }

  /// MSG_WIN 的 hud 部分：落胜负结果并清等待态。
  ///
  /// 定时器回收（计时/战斗演出）分别由 hud 与 effect 各自负责，
  /// 由编排层统一调用。
  void applyWin(MsgWin msg) {
    final myController = _myController;
    final didWin = msg.winPlayer == myController;
    state = state.copyWith(
      waitingForOpponent: false,
      duelResult: <String, Object?>{
        'didWin': didWin,
        'winPlayer': msg.winPlayer,
        'reason': msg.reason,
        'selfName': ref
            .read(duelBoardProvider)
            .playerNameOf(
              myController,
              state.players,
              turnCount: state.turnCount,
            ),
        'opponentName': ref
            .read(duelBoardProvider)
            .playerNameOf(
              1 - myController,
              state.players,
              turnCount: state.turnCount,
            ),
        'selfLp': state.selfLp,
        'opponentLp': state.opponentLp,
      },
    );
    _log.addLog(didWin ? '决斗胜利。' : '决斗失败。');
  }

  /// 对局结束：停掉本地计时器，避免胜负已分后倒计时继续跑。
  void cancelTimeLimitTimer() {
    _timeLimitTimer?.cancel();
    _timeLimitTimer = null;
  }

  /// STOC_TIME_LIMIT：同步被计时方的剩余时间并本地倒数。
  ///
  /// - 倒计时只递减「本条消息正在计时」的玩家；该玩家归零即停表，
  ///   不再以「双方都归零」为条件（对方残留的旧时间值会让旧实现
  ///   的定时器永不取消）。
  /// - 这里不再回 CTOS_TIME_CONFIRM：duelink_socket 的 SocketDuelService
  ///   已在收到 STOC_TIME_LIMIT 时自动确认（srvpro 系服务器在收到确认前
  ///   会挂起后续回包）。在此重复确认会导致每条 TIME_LIMIT 双发
  ///   CTOS_TIME_CONFIRM，使服务器计时同步错乱。
  void handleTimeLimit(StocTimeLimit msg) {
    final player = msg.player;
    final left = msg.leftTime;
    state = player == _myController
        ? state.copyWith(selfTimeLeft: left)
        : state.copyWith(opponentTimeLeft: left);
    _timeLimitTimer?.cancel();
    _timeLimitTimer = null;
    if (left > 0) {
      _timeLimitTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (_disposed) return;
        final isSelf = player == _myController;
        final timedLeft = isSelf ? state.selfTimeLeft : state.opponentTimeLeft;
        if (timedLeft <= 0) {
          // 被计时方已归零：停表（服务端会另行下发超时裁决）。
          _timeLimitTimer?.cancel();
          _timeLimitTimer = null;
          return;
        }
        final next = timedLeft - 1;
        state = isSelf
            ? state.copyWith(selfTimeLeft: next)
            : state.copyWith(opponentTimeLeft: next);
        if (next <= 0) {
          _timeLimitTimer?.cancel();
          _timeLimitTimer = null;
        }
      });
    }
  }
}
