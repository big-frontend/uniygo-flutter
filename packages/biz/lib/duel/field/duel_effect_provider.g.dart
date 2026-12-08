// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'duel_effect_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// 纯表现事件的 Notifier：召唤/抽卡/洗切/战斗演出的 tick 与事件快照。
///
/// 拆分自原 `DuelFieldNotifier`。写这里的事件 tick 都是表现层的
/// 「单调序号」；读 board 只用于算出该播什么（谁抽的卡、场上有哪张卡、
/// 谁是本机），不写 board 字段。
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。

@ProviderFor(DuelEffectNotifier)
final duelEffectProvider = DuelEffectNotifierProvider._();

/// 纯表现事件的 Notifier：召唤/抽卡/洗切/战斗演出的 tick 与事件快照。
///
/// 拆分自原 `DuelFieldNotifier`。写这里的事件 tick 都是表现层的
/// 「单调序号」；读 board 只用于算出该播什么（谁抽的卡、场上有哪张卡、
/// 谁是本机），不写 board 字段。
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。
final class DuelEffectNotifierProvider
    extends $NotifierProvider<DuelEffectNotifier, DuelEffectState> {
  /// 纯表现事件的 Notifier：召唤/抽卡/洗切/战斗演出的 tick 与事件快照。
  ///
  /// 拆分自原 `DuelFieldNotifier`。写这里的事件 tick 都是表现层的
  /// 「单调序号」；读 board 只用于算出该播什么（谁抽的卡、场上有哪张卡、
  /// 谁是本机），不写 board 字段。
  /// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
  /// override 隔离。
  DuelEffectNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'duelEffectProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$duelEffectNotifierHash();

  @$internal
  @override
  DuelEffectNotifier create() => DuelEffectNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DuelEffectState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DuelEffectState>(value),
    );
  }
}

String _$duelEffectNotifierHash() =>
    r'efe0b82b4bb71fe3a878030abcbf52bea0acee37';

/// 纯表现事件的 Notifier：召唤/抽卡/洗切/战斗演出的 tick 与事件快照。
///
/// 拆分自原 `DuelFieldNotifier`。写这里的事件 tick 都是表现层的
/// 「单调序号」；读 board 只用于算出该播什么（谁抽的卡、场上有哪张卡、
/// 谁是本机），不写 board 字段。
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。

abstract class _$DuelEffectNotifier extends $Notifier<DuelEffectState> {
  DuelEffectState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<DuelEffectState, DuelEffectState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<DuelEffectState, DuelEffectState>,
              DuelEffectState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
