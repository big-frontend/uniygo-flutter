import 'package:duelink/duelink.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../states/duel_shuffle_state.dart';

part 'duel_shuffle_provider.g.dart';

// ──────────────────────────────────────────
// Notifier：只写 DuelShuffleState（洗切内容）
// ──────────────────────────────────────────

/// 洗切状态 Notifier：谁洗了哪个卡组、第几次、换过哪些卡位，并推进播放层
/// 用于 diff 的计数/触发方。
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

  /// MSG_SHUFFLE_DECK：主卡组洗切。
  void applyDeckShuffle(int player, {int myController = 0}) {
    state = state.withDeckShuffle(player, myController: myController);
  }

  /// MSG_SHUFFLE_EXTRA：额外卡组洗切。
  void applyExtraShuffle(int player, {int myController = 0}) {
    state = state.withExtraShuffle(player, myController: myController);
  }

  /// MSG_SHUFFLE_SET_CARD：盖放卡位置随机交换。
  ///
  /// 记录「交换前卡位 + 叠放素材位」，播放层按计数与卡位播放换位动效。
  void applySetCardShuffle(MsgShuffleSetCard msg) {
    state = state.withSetCardShuffle(
      zone: msg.zone,
      from: msg.fromLocations,
      overlay: msg.overlayLocations,
    );
  }

  /// MSG_SHUFFLE_HAND：手牌重排（手牌内容本身归 board）。
  void applyHandShuffle(int player) {
    state = state.withHandShuffle(player);
  }
}
