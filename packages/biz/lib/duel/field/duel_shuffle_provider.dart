import 'package:duelink/duelink.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../states/duel_shuffle_state.dart';

part 'duel_shuffle_provider.g.dart';

// ──────────────────────────────────────────
// Notifier：只写 DuelShuffleState（洗切内容）
// ──────────────────────────────────────────

/// 洗切**内容**的 Notifier：谁洗了哪个卡组、第几次、翻开了哪些卡。
///
/// 与动效分工：粒子/抖动的 tick 仍在 [DuelEffectNotifier]（纯表现），
/// 本类只记事实——与 MSG_DRAW「卡内容归 board、抽卡动画归 effect」同构。
/// 因此本类不读 board，也不需要 myController，天然无跨层依赖。
/// keepAlive: true；按房间 ProviderScope override 隔离。
@Riverpod(keepAlive: true)
class DuelShuffleNotifier extends _$DuelShuffleNotifier {
  @override
  DuelShuffleState build() => const DuelShuffleState();

  /// MSG_START（首局或 Match 局间）：洗切信号全部归零。
  ///
  /// 洗切是「表现层 tick」，新一局如果沿用上一局的 tick，表现层会以为
  /// 期间发生了洗切（tick diff）而补播一次动画。由编排层在事实重置之后、
  /// 清表现残留时调用。
  void applyStart(MsgStart msg) {
    state = const DuelShuffleState();
  }

  /// MSG_SHUFFLE_DECK：主卡组洗切（内容段）。
  void applyDeckShuffle(int player) {
    state = state.withDeckShuffle(player);
  }

  /// MSG_SHUFFLE_EXTRA：额外卡组洗切（内容段）。
  void applyExtraShuffle(int player) {
    state = state.withExtraShuffle(player);
  }

  /// MSG_SHUFFLE_SET_CARD：盖放卡位置随机交换（内容段）。
  ///
  /// 记录「交换前卡位 + 叠放素材位」，动效由 effect 的 tick 驱动。
  void applySetCardShuffle(MsgShuffleSetCard msg) {
    state = state.withSetCardShuffle(
      zone: msg.zone,
      from: msg.fromLocations,
      overlay: msg.overlayLocations,
    );
  }

  /// MSG_SHUFFLE_HAND：手牌重排（内容段；手牌内容本身归 board）。
  void applyHandShuffle(int player) {
    state = state.withHandShuffle(player);
  }
}
