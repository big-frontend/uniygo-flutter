import 'package:duelink/duelink.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'duel_board_provider.dart';
import 'duel_card_info_provider.dart';
import '../states/duel_chain_state.dart';

part 'duel_chain_provider.g.dart';

// ──────────────────────────────────────────
// Notifier：只写 DuelChainState
// ──────────────────────────────────────────

/// 连锁链的 Notifier。
///
/// 拆分自原 `DuelFieldNotifier`：只写 chains / chainSealed；
/// 卡名查询（CHAINING 的战报要用卡名）经 board 转发，跨 provider 的
/// 复合消息交给 `DuelMessageRouter` 编排。
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。
@Riverpod(keepAlive: true)
class DuelChainNotifier extends _$DuelChainNotifier {
  @override
  DuelChainState build() => const DuelChainState();

  /// 卡名/战报都归 board：这里只做调用转发。
  DuelCardInfoNotifier get _cardInfo =>
      ref.read(duelCardInfoProvider.notifier);

  /// 新对局开始：清空上一局残留的连锁栈。
  void clearForNewDuel() {
    state = state.copyWith(chains: const [], clearSolving: true);
  }

  /// MSG_CHAINING：入链，返回卡名供调用方拼战报。
  String? applyChaining(dynamic data) {
    final msg = data as MsgChaining;
    state = state.copyWith(
      chains: [
        ...state.chains,
        ChainLink(
          code: msg.code,
          controller: msg.location.controller,
          zone: msg.location.location,
          sequence: msg.location.sequence,
        ),
      ],
      // 入链即结束上一环的「结算中」状态（正常流程里入链都发生在结算前）。
      clearSolving: true,
    );
    return _cardInfo.getCardInfo(msg.code)?.name ?? '卡片';
  }

  void handleChained(MsgChained msg) {
    // 协议的 chainIndex 从 1 起（chaincount），战报里直接显示。

  }

  /// MSG_CHAIN_SOLVING：协议 chainIndex 从 1 起，内部下标 -1。
  void handleChainSolving(MsgChainSolving msg) {
    final index = msg.chainIndex - 1;
    if (index < 0 || index >= state.chains.length) return;
    state = state.copyWith(solvingIndex: index);
  }

  /// MSG_CHAIN_SOLVED：该环处理完，标记 solved 并结束「结算中」高亮。
  void handleChainSolved(MsgChainSolved msg) {
    final index = msg.solvedIndex - 1;
    if (index < 0 || index >= state.chains.length) return;
    final chains = [...state.chains];
    chains[index] = chains[index].copyWith(solved: true);
    state = state.copyWith(
      chains: chains,
      clearSolving: state.solvingIndex == index,
    );
  }

  /// MSG_CHAIN_END：连锁全部处理完，清空连锁栈。
  void handleChainEnd(dynamic data) {
    state = state.copyWith(chains: const [], clearSolving: true);
  }

  void setChainSealed(bool sealed) {
    state = state.copyWith(chainSealed: sealed);
  }

  /// 标记该环效果不处理（如永续魔法在结算前离场），区别于无效。
  void markNotResolved(int index) {
    if (index < 0 || index >= state.chains.length) return;
    final chains = [...state.chains];
    chains[index] = chains[index].copyWith(notResolved: true);
    state = state.copyWith(chains: chains);
  }

  /// 标记连锁被无效 / 效果被无效；保留链环，CL 序号不错位。
  ///
  /// [index] 是 [state.chains] 的 0 起下标；协议里的 chaincount 从 1 起，
  /// 调用方需要先 -1。
  void negateChain(int index, {bool disabled = false}) {
    if (index < 0 || index >= state.chains.length) return;
    final link = state.chains[index];
    final next = link.copyWith(
      negated: disabled ? link.negated : true,
      disabled: disabled || link.disabled,
    );
    final chains = [...state.chains];
    chains[index] = next;
    state = state.copyWith(chains: chains);
  }
}
