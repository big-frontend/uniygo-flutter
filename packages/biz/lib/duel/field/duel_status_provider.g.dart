// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'duel_status_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// 双方状态（阶段/计时/胜负）的 Notifier；LP 归 `DuelLpNotifier`。
///
/// 拆分自原 `DuelFieldNotifier`：只写 hud 字段；需要我方引擎编号
/// （board 字段）时按 read 取，跨 provider 的复合消息交给
/// `DuelMessageRouter` 编排。战报统一经 board.addLog 落盘。
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。

@ProviderFor(DuelStatusNotifier)
final duelStatusProvider = DuelStatusNotifierProvider._();

/// 双方状态（阶段/计时/胜负）的 Notifier；LP 归 `DuelLpNotifier`。
///
/// 拆分自原 `DuelFieldNotifier`：只写 hud 字段；需要我方引擎编号
/// （board 字段）时按 read 取，跨 provider 的复合消息交给
/// `DuelMessageRouter` 编排。战报统一经 board.addLog 落盘。
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。
final class DuelStatusNotifierProvider
    extends $NotifierProvider<DuelStatusNotifier, DuelStatusState> {
  /// 双方状态（阶段/计时/胜负）的 Notifier；LP 归 `DuelLpNotifier`。
  ///
  /// 拆分自原 `DuelFieldNotifier`：只写 hud 字段；需要我方引擎编号
  /// （board 字段）时按 read 取，跨 provider 的复合消息交给
  /// `DuelMessageRouter` 编排。战报统一经 board.addLog 落盘。
  /// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
  /// override 隔离。
  DuelStatusNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'duelStatusProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$duelStatusNotifierHash();

  @$internal
  @override
  DuelStatusNotifier create() => DuelStatusNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DuelStatusState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DuelStatusState>(value),
    );
  }
}

String _$duelStatusNotifierHash() =>
    r'00a988f07837c7a95b860262ddbab4eab9b73b89';

/// 双方状态（阶段/计时/胜负）的 Notifier；LP 归 `DuelLpNotifier`。
///
/// 拆分自原 `DuelFieldNotifier`：只写 hud 字段；需要我方引擎编号
/// （board 字段）时按 read 取，跨 provider 的复合消息交给
/// `DuelMessageRouter` 编排。战报统一经 board.addLog 落盘。
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。

abstract class _$DuelStatusNotifier extends $Notifier<DuelStatusState> {
  DuelStatusState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<DuelStatusState, DuelStatusState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<DuelStatusState, DuelStatusState>,
              DuelStatusState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
