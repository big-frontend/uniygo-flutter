part of '../duel_field_game.dart';

/// 调试预览专用 mixin：不订阅 Provider，直接注入领域状态驱动场景。
///
/// 不属于正式对局链路；调试页通过本地子类 `extends DuelFieldGame`,
/// `with DuelFieldPreviewMixin` 使用（构造时传 `listenProviders: false`）。
mixin DuelFieldPreviewMixin on DuelFieldGame {
  /// 用领域状态刷新场景，支持在无 Provider 推送时触发召唤 / LP 等
  /// 表现层事件。
  ///
  /// [chain] 传入真实连锁状态即可驱动连锁角标（CL 序号 / 无效 BAN 覆盖层）；
  /// [activatableZoneKeys] 供预览页模拟「可发动红点」。
  /// [shuffle] / [confirm] 驱动洗切角标、盖放换位、卡组翻开与确认浮层；
  /// [drawEvent] 非空时提交一条抽牌事件（手牌栏隐藏的末尾卡揭示）；
  /// [selfHandShuffleTick] / [oppHandShuffleTick] 驱动手牌栏洗切重排；
  /// [selectedFieldKeys] 等选择态驱动可点击/已选高亮与放置目标槽。
  void applyPreviewState({
    DuelBoardState? board,
    DuelAttackState? attack,
    DuelStatusState? status,
    DuelLpState? lp,
    DuelShuffleState? shuffle,
    DuelChainState? chain,
    CardConfirmState? confirm,
    Set<String> activatableZoneKeys = const {},
    DrawAnimationEvent? drawEvent,
    int? selfHandShuffleTick,
    int? oppHandShuffleTick,
    Set<String> selectedFieldKeys = const {},
    Set<String> selectableFieldKeys = const {},
    Set<String> placeTargetFieldKeys = const {},
    Set<int> selectableHandSequences = const {},
    Set<int> selectedHandSequences = const {},
    int? selectedHandSequence,
  }) {
    if (listenProviders) {
      throw StateError('applyPreviewState requires listenProviders: false');
    }
    if (selfHandShuffleTick != null) {
      _selfHandShuffleTick = selfHandShuffleTick;
    }
    if (oppHandShuffleTick != null) {
      _oppHandShuffleTick = oppHandShuffleTick;
    }
    _commitState(
      board: board ?? boardState,
      attack: attack ?? attackState,
      status: status ?? statusState,
      lp: lp ?? lpState,
      shuffle: shuffle ?? shuffleState,
      chain: chain ?? chainState,
      confirm: confirm ?? confirmState,
      selfIsDuelist: true,
      selectPromptMode: _selectPromptMode,
      selectedHandSequence: selectedHandSequence,
      selectableHandSequences: selectableHandSequences,
      selectedHandSequences: selectedHandSequences,
      selectedFieldKeys: selectedFieldKeys,
      selectableFieldKeys: selectableFieldKeys,
      placeTargetFieldKeys: placeTargetFieldKeys,
      activatableZoneKeys: activatableZoneKeys,
    );
    if (drawEvent != null) submitDrawEvent(drawEvent);
  }
}
