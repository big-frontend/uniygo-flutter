// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'duel_chain_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// 连锁链的 Notifier。
///
/// 拆分自原 `DuelFieldNotifier`：只写 chains / chainSealed；
/// 卡名查询（CHAINING 的战报要用卡名）经 board 转发，跨 provider 的
/// 复合消息交给 `DuelFieldOrchestrator` 编排。
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。

@ProviderFor(DuelChainNotifier)
final duelChainProvider = DuelChainNotifierProvider._();

/// 连锁链的 Notifier。
///
/// 拆分自原 `DuelFieldNotifier`：只写 chains / chainSealed；
/// 卡名查询（CHAINING 的战报要用卡名）经 board 转发，跨 provider 的
/// 复合消息交给 `DuelFieldOrchestrator` 编排。
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。
final class DuelChainNotifierProvider
    extends $NotifierProvider<DuelChainNotifier, DuelChainState> {
  /// 连锁链的 Notifier。
  ///
  /// 拆分自原 `DuelFieldNotifier`：只写 chains / chainSealed；
  /// 卡名查询（CHAINING 的战报要用卡名）经 board 转发，跨 provider 的
  /// 复合消息交给 `DuelFieldOrchestrator` 编排。
  /// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
  /// override 隔离。
  DuelChainNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'duelChainProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$duelChainNotifierHash();

  @$internal
  @override
  DuelChainNotifier create() => DuelChainNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DuelChainState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DuelChainState>(value),
    );
  }
}

String _$duelChainNotifierHash() => r'c178df80052db32d018233c11be360850046f6d8';

/// 连锁链的 Notifier。
///
/// 拆分自原 `DuelFieldNotifier`：只写 chains / chainSealed；
/// 卡名查询（CHAINING 的战报要用卡名）经 board 转发，跨 provider 的
/// 复合消息交给 `DuelFieldOrchestrator` 编排。
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。

abstract class _$DuelChainNotifier extends $Notifier<DuelChainState> {
  DuelChainState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<DuelChainState, DuelChainState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<DuelChainState, DuelChainState>,
              DuelChainState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
