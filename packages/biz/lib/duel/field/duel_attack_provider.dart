import 'package:duelink/duelink.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../util/field_zone_key.dart';
import '../states/duel_attack_state.dart';
import '../states/duel_effect_events.dart';
import 'duel_board_provider.dart';

part 'duel_attack_provider.g.dart';

/// 攻击会话 Notifier：独立管理攻击宣言 → 战斗结算 → 结束的生命周期。
///
/// 一场战斗只产生一条攻击会话：`MSG_ATTACK` 开启，`MSG_BATTLE` 更新数值，
/// 之后由攻击无效、参战怪兽离场、伤害步骤结束、战斗被打断或终局消息结束。
/// 表现层（2D 光束、3D 信息牌、音效等）订阅本状态并自行决定收尾动画；
/// 棋盘事实（卡在哪里、攻守数值）仍归 [DuelBoardNotifier]。
///
/// keepAlive: true；按房间 ProviderScope override 隔离。
@Riverpod(keepAlive: true)
class DuelAttackNotifier extends _$DuelAttackNotifier {
  @override
  DuelAttackState build() => const DuelAttackState();

  /// 读取场上卡名（未知时回退卡查缓存或占位「怪兽」）。
  String _fieldCardName(String zoneKey) =>
      ref.read(duelBoardProvider.notifier).fieldCardName(zoneKey);

  /// MSG_ATTACK（攻击宣言）：开启新攻击会话并保存攻守快照。
  void start(MsgAttack msg) {
    final board = ref.read(duelBoardProvider);
    final from = zoneKeyOf(
      msg.attacker.controller,
      msg.attacker.location,
      msg.attacker.sequence,
    );
    final to = msg.target != null
        ? zoneKeyOf(
            msg.target!.controller,
            msg.target!.location,
            msg.target!.sequence,
          )
        : null;
    final attackerCard = board.fieldCards[from];
    final defenderCard = to == null ? null : board.fieldCards[to];
    state = state.copyWith(
      lastAttackFrom: from,
      lastAttackTo: to,
      attackEventId: state.attackEventId + 1,
      phase: AttackPresentationPhase.declared,
      attackPresentationEnd: null,
      battlePresentation: BattlePresentation(
        attackerZoneKey: from,
        defenderZoneKey: to,
        attackerName: _fieldCardName(from),
        defenderName: to == null ? null : _fieldCardName(to),
        // 宣言阶段即带上场上已知攻防（MSG_BATTLE 到达后以服务端数值
        // 覆盖）：信息牌不再经过「ATK ?」占位期；里侧守备攻防本身
        // 未知（null），维持 '?' 语义。
        attackerAttack: attackerCard?.attack,
        attackerDefense: attackerCard?.defense,
        attackerPosition: attackerCard?.position,
        defenderAttack: defenderCard?.attack,
        defenderDefense: defenderCard?.defense,
        defenderPosition: defenderCard?.position,
      ),
    );
  }

  /// MSG_BATTLE（战斗结算）：用服务端结算值覆盖战斗信息牌。
  void updateBattle(MsgBattle msg) {
    final attackerZoneKey = zoneKeyOf(
      msg.attacker.controller,
      msg.attacker.location,
      msg.attacker.sequence,
    );
    final defenderZoneKey = msg.hasDefender
        ? zoneKeyOf(
            msg.defender.controller,
            msg.defender.location,
            msg.defender.sequence,
          )
        : null;
    final base =
        state.battlePresentation ??
        BattlePresentation(
          attackerZoneKey: attackerZoneKey,
          defenderZoneKey: defenderZoneKey,
          attackerName: _fieldCardName(attackerZoneKey),
          defenderName: defenderZoneKey == null
              ? null
              : _fieldCardName(defenderZoneKey),
        );
    final presentation = base.copyWith(
      attackerZoneKey: attackerZoneKey,
      defenderZoneKey: defenderZoneKey,
      attackerName: _fieldCardName(attackerZoneKey),
      defenderName: defenderZoneKey == null
          ? null
          : _fieldCardName(defenderZoneKey),
      attackerAttack: msg.attackerAttack,
      attackerDefense: msg.attackerDefense,
      attackerPosition: msg.attackerPosition,
      defenderAttack: msg.hasDefender ? msg.defenderAttack : null,
      defenderDefense: msg.hasDefender ? msg.defenderDefense : null,
      defenderPosition: msg.hasDefender ? msg.defenderPosition : null,
    );
    state = state.copyWith(
      phase: AttackPresentationPhase.battleResolved,
      battlePresentation: presentation,
      attackPresentationEnd: null,
    );
  }

  /// 结束当前攻击会话；没有进行中的会话时幂等，不覆盖上一次结束事件。
  void end(AttackPresentationEndReason reason) {
    if (state.battlePresentation == null) return;
    state = state.copyWith(
      phase: AttackPresentationPhase.ended,
      battlePresentation: null,
      attackPresentationEnd: AttackPresentationEnd(
        attackEventId: state.attackEventId,
        reason: reason,
      ),
      lastAttackFrom: null,
      lastAttackTo: null,
    );
  }

  /// 处理 MSG_MOVE：当前攻击方/守方离开原怪兽区时立即结束攻击会话。
  void onCardMoved(MsgMove msg) {
    final presentation = state.battlePresentation;
    if (presentation == null) return;
    // 叠放素材从宿主取下时 from 指向宿主槽位，不能当成宿主离场。
    if (msg.from.isOverlay) return;
    final board = ref.read(duelBoardProvider);
    final fromKey = board.fieldCardKey(
      msg.from.controller,
      msg.from.location,
      msg.from.sequence,
    );
    if (fromKey != presentation.attackerZoneKey &&
        fromKey != presentation.defenderZoneKey) {
      return;
    }
    final toOnField =
        (msg.to.location &
            (CARD_ZONE_MZONE | CARD_ZONE_SZONE | CARD_ZONE_FZONE)) !=
        0;
    if (msg.to.isOverlay || !toOnField) {
      end(AttackPresentationEndReason.combatantLeftField);
      return;
    }
    final toKey = board.fieldCardKey(
      msg.to.controller,
      msg.to.location,
      msg.to.sequence,
    );
    if (toKey != fromKey) {
      end(AttackPresentationEndReason.combatantLeftField);
    }
  }

  /// MSG_START / 新对局：清掉攻击演出残留，保留单调递增 id。
  void clearForNewDuel() {
    state = state.copyWith(
      phase: AttackPresentationPhase.idle,
      battlePresentation: null,
      attackPresentationEnd: null,
      lastAttackFrom: null,
      lastAttackTo: null,
    );
  }
}
