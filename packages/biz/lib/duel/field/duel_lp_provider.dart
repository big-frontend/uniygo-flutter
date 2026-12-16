import 'package:applog/console.dart' as console;
import 'package:duelink/duelink.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../states/duel_lp_state.dart';

part 'duel_lp_provider.g.dart';

/// 双方 LP 与 LP 变动事件的 Notifier。
///
/// 从 `DuelStatusNotifier` 抽离：LP 数值、增减增量事件与 toast 事件流由
/// 自己持有，阶段/计时/胜负仍归 `DuelStatusNotifier`。
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。
@Riverpod(keepAlive: true)
class DuelLpNotifier extends _$DuelLpNotifier {
  /// 我方引擎玩家编号（MSG_START 按 isPlayer0 登记）。
  int myController = 0;

  @override
  DuelLpState build() => const DuelLpState();

  /// MSG_START 的 LP 部分：双方初始 LP 与满格基准。
  void applyStart(MsgStart msg) {
    myController = msg.isPlayer0 ? 0 : 1;
    final isPlayer0 = msg.isPlayer0;
    state = state.copyWith(
      selfLp: isPlayer0 ? msg.life1 : msg.life2,
      opponentLp: isPlayer0 ? msg.life2 : msg.life1,
      // 初始 LP 是 LP 条的满格基准：取双方最大值兜底（标准规则双方相等）。
      startLp: msg.life1 > msg.life2 ? msg.life1 : msg.life2,
      inDamageStep: false,
    );
  }

  /// MSG_DAMAGE_STEP_START：进入伤害步骤（LP 变动动效开关）。
  void handleDamageStepStart() {
    state = state.copyWith(inDamageStep: true);
  }

  /// MSG_DAMAGE_STEP_END / 攻击被无效：退出伤害步骤。
  void handleDamageStepEnd() {
    state = state.copyWith(inDamageStep: false);
  }

  void handleDamage(dynamic data) {
    final msg = data as MsgDamage;
    _applyLpChange(msg.player, -msg.value);
    _pushLpChange(msg.player, -msg.value, LpChangeKind.damage);
  }

  void handleRecover(dynamic data) {
    final msg = data as MsgRecover;
    _applyLpChange(msg.player, msg.value);
    _pushLpChange(msg.player, msg.value, LpChangeKind.recover);
  }

  void handleLpUpdate(dynamic data) {
    final msg = data as MsgLpUpdate;
    final isSelf = msg.player == myController;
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
    if (player == myController) {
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
}
