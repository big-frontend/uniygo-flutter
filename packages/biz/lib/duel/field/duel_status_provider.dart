import 'dart:async';

import 'package:duelink/duelink.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'duel_board_provider.dart';
import 'duel_lp_provider.dart';
import 'duel_log_provider.dart';
import '../states/duel_status_state.dart';

part 'duel_status_provider.g.dart';

// ──────────────────────────────────────────
// Notifier：只写 DuelStatusState
// ──────────────────────────────────────────

/// 双方状态（阶段/计时/胜负）的 Notifier；LP 归 `DuelLpNotifier`。
///
/// 拆分自原 `DuelFieldNotifier`：只写 hud 字段；需要我方引擎编号
/// （board 字段）时按 read 取，跨 provider 的复合消息交给
/// `DuelMessageRouter` 编排。战报统一经 board.addLog 落盘。
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。
@Riverpod(keepAlive: true)
class DuelStatusNotifier extends _$DuelStatusNotifier {
  Timer? _timeLimitTimer;

  bool _disposed = false;

  @override
  DuelStatusState build() {
    ref.onDispose(() => _disposed = true);
    return const DuelStatusState();
  }

  /// 同步房间玩家列表，供日志文案与玩家名解析。
  void syncPlayers(List<PlayerInfo> players) {
    state = state.copyWith(players: players);
  }

  // ──────────────────────────────────────────
  // 开局 / 回合 / 等待
  // ──────────────────────────────────────────

  /// 我方引擎玩家编号：MSG_START 时按 isPlayer0 登记。
  ///
  /// 本层需要「谁是我」来判断 LP 记在哪一侧、胜负归属、计时归属；
  /// 放在成员里比每个方法都从 board 现取更稳（board 的编号要等它自己的
  /// applyStart 落定，两个 provider 的调用顺序不该影响判定）。
  int myController = 0;

  /// MSG_START 的 hud 部分：登记座位 + 双方 LP、初始 LP 基准、回合计数与残留清空。
  ///
  /// 卡组数量 / 场地清空属 board，由编排层另行写入。
  void applyStart(MsgStart msg) {
    myController = msg.isPlayer0 ? 0 : 1;
    state = state.copyWith(
      turnCount: 1,
      // Match 局间重开：清掉上一局残留的胜负结果与阶段/回合玩家
      // （MSG_NEW_TURN / MSG_NEW_PHASE 随后即会刷新）。
      duelResult: null,
      phase: DuelPhase.idle,
      currentPlayer: 0,
    );
  }

  void handleNewTurn(dynamic data) {
    final msg = data as MsgNewTurn;
    state = state.copyWith(
      currentPlayer: msg.player,
      turnCount: state.turnCount + 1,
    );
  }

  /// MSG_TAG_SWAP：Tag 换人生命周期动效（手牌重排 + 卡组顶公开）。
  void handleTagSwap(int player) {
    state = state.copyWith(
      tagSwapPlayer: player,
      tagSwapTick: state.tagSwapTick + 1,
    );
  }

  /// MSG_MATCH_KILL：对局被服务器终止的生命周期动效。
  void handleMatchKill(int value) {
    state = state.copyWith(
      matchKillValue: value,
      matchKillTick: state.matchKillTick + 1,
    );
  }

  // ──────────────────────────────────────────
  // 阶段 / 计时 / 胜负
  // ──────────────────────────────────────────

  /// onDuelPhaseMessage 流驱动：更新阶段并按需记战报。
  ///
  /// 阶段合法性（enableBp/enableM2/enableEp）只由服务端下发的
  /// MSG_SELECT_IDLE_CMD / MSG_SELECT_BATTLE_CMD 驱动，这里不做本地推断。
  void setPhaseFromStream(DuelPhase phase) {
    state = state.copyWith(phase: phase);
  }

  /// MSG_WIN 的 hud 部分：落胜负结果并清等待态。
  ///
  /// 定时器回收（计时/战斗演出）分别由 hud 与 effect 各自负责，
  /// 由编排层统一调用。
  void applyWin(MsgWin msg) {
    final didWin = msg.winPlayer == myController;
    final lp = ref.read(duelLpProvider);
    state = state.copyWith(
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
        'selfLp': lp.selfLp,
        'opponentLp': lp.opponentLp,
      },
    );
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
    state = player == myController
        ? state.copyWith(selfTimeLeft: left)
        : state.copyWith(opponentTimeLeft: left);
    _timeLimitTimer?.cancel();
    _timeLimitTimer = null;
    if (left > 0) {
      _timeLimitTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (_disposed) return;
        final isSelf = player == myController;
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
