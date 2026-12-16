// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'duel_lp_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// 双方 LP 与 LP 变动事件的 Notifier。
///
/// 从 `DuelStatusNotifier` 抽离：LP 数值、增减增量事件与 toast 事件流由
/// 自己持有，阶段/计时/胜负仍归 `DuelStatusNotifier`。
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。

@ProviderFor(DuelLpNotifier)
final duelLpProvider = DuelLpNotifierProvider._();

/// 双方 LP 与 LP 变动事件的 Notifier。
///
/// 从 `DuelStatusNotifier` 抽离：LP 数值、增减增量事件与 toast 事件流由
/// 自己持有，阶段/计时/胜负仍归 `DuelStatusNotifier`。
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。
final class DuelLpNotifierProvider
    extends $NotifierProvider<DuelLpNotifier, DuelLpState> {
  /// 双方 LP 与 LP 变动事件的 Notifier。
  ///
  /// 从 `DuelStatusNotifier` 抽离：LP 数值、增减增量事件与 toast 事件流由
  /// 自己持有，阶段/计时/胜负仍归 `DuelStatusNotifier`。
  /// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
  /// override 隔离。
  DuelLpNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'duelLpProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$duelLpNotifierHash();

  @$internal
  @override
  DuelLpNotifier create() => DuelLpNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DuelLpState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DuelLpState>(value),
    );
  }
}

String _$duelLpNotifierHash() => r'9721b901593e8e0d7f678bef615b7f41bf8a99b6';

/// 双方 LP 与 LP 变动事件的 Notifier。
///
/// 从 `DuelStatusNotifier` 抽离：LP 数值、增减增量事件与 toast 事件流由
/// 自己持有，阶段/计时/胜负仍归 `DuelStatusNotifier`。
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。

abstract class _$DuelLpNotifier extends $Notifier<DuelLpState> {
  DuelLpState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<DuelLpState, DuelLpState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<DuelLpState, DuelLpState>,
              DuelLpState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
