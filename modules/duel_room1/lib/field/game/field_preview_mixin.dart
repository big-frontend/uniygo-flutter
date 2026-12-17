part of '../duel_field_game.dart';

/// 调试预览专用 mixin：不订阅 Provider，直接注入领域状态驱动场景。
///
/// 不属于正式对局链路；调试页通过本地子类 `extends DuelFieldGame`,
/// `with DuelFieldPreviewMixin` 使用（构造时传 `listenProviders: false`）。
mixin DuelFieldPreviewMixin on DuelFieldGame {
  /// 用领域状态刷新场景，支持在无 Provider 推送时触发召唤 / LP 等
  /// 表现层事件。
  void applyPreviewState({
    DuelBoardState? board,
    DuelStatusState? status,
    DuelLpState? lp,
  }) {
    if (listenProviders) {
      throw StateError('applyPreviewState requires listenProviders: false');
    }
    _commitState(
      board: board ?? boardState,
      status: status ?? statusState,
      lp: lp ?? lpState,
      shuffle: shuffleState,
      chain: chainState,
      confirm: confirmState,
      selfIsDuelist: true,
      selectPromptMode: _selectPromptMode,
      selectedHandSequence: _selectedHandSequence,
      selectableHandSequences: _inlineSelectableHandSequences,
      selectedHandSequences: _inlineSelectedHandSequences,
      selectedFieldKeys: _inlineSelectedFieldKeys,
      selectableFieldKeys: _inlineSelectableFieldKeys,
      placeTargetFieldKeys: _placeTargetFieldKeys,
      activatableZoneKeys: _activatableZoneKeys,
    );
  }
}
