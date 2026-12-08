// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'duel_hud_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// 双方状态（LP/阶段/计时/胜负）的 Notifier。
///
/// 拆分自原 `DuelFieldNotifier`：只写 hud 字段；需要我方引擎编号
/// （board 字段）时按 read 取，跨 provider 的复合消息交给
/// `DuelFieldOrchestrator` 编排。战报统一经 board.addLog 落盘。
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。

@ProviderFor(DuelHudNotifier)
final duelHudProvider = DuelHudNotifierProvider._();

/// 双方状态（LP/阶段/计时/胜负）的 Notifier。
///
/// 拆分自原 `DuelFieldNotifier`：只写 hud 字段；需要我方引擎编号
/// （board 字段）时按 read 取，跨 provider 的复合消息交给
/// `DuelFieldOrchestrator` 编排。战报统一经 board.addLog 落盘。
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。
final class DuelHudNotifierProvider
    extends $NotifierProvider<DuelHudNotifier, DuelHudState> {
  /// 双方状态（LP/阶段/计时/胜负）的 Notifier。
  ///
  /// 拆分自原 `DuelFieldNotifier`：只写 hud 字段；需要我方引擎编号
  /// （board 字段）时按 read 取，跨 provider 的复合消息交给
  /// `DuelFieldOrchestrator` 编排。战报统一经 board.addLog 落盘。
  /// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
  /// override 隔离。
  DuelHudNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'duelHudProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$duelHudNotifierHash();

  @$internal
  @override
  DuelHudNotifier create() => DuelHudNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DuelHudState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DuelHudState>(value),
    );
  }
}

String _$duelHudNotifierHash() => r'c61a3a302933b341d16046580729b5a7b00b82e4';

/// 双方状态（LP/阶段/计时/胜负）的 Notifier。
///
/// 拆分自原 `DuelFieldNotifier`：只写 hud 字段；需要我方引擎编号
/// （board 字段）时按 read 取，跨 provider 的复合消息交给
/// `DuelFieldOrchestrator` 编排。战报统一经 board.addLog 落盘。
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。

abstract class _$DuelHudNotifier extends $Notifier<DuelHudState> {
  DuelHudState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<DuelHudState, DuelHudState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<DuelHudState, DuelHudState>,
              DuelHudState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
