// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'duel_shuffle_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// 洗切**内容**的 Notifier：谁洗了哪个卡组、第几次、翻开了哪些卡。
///
/// 与动效分工：粒子/抖动的 tick 仍在 [DuelEffectNotifier]（纯表现），
/// 本类只记事实——与 MSG_DRAW「卡内容归 board、抽卡动画归 effect」同构。
/// 因此本类不读 board，也不需要 myController，天然无跨层依赖。
/// keepAlive: true；按房间 ProviderScope override 隔离。

@ProviderFor(DuelShuffleNotifier)
final duelShuffleProvider = DuelShuffleNotifierProvider._();

/// 洗切**内容**的 Notifier：谁洗了哪个卡组、第几次、翻开了哪些卡。
///
/// 与动效分工：粒子/抖动的 tick 仍在 [DuelEffectNotifier]（纯表现），
/// 本类只记事实——与 MSG_DRAW「卡内容归 board、抽卡动画归 effect」同构。
/// 因此本类不读 board，也不需要 myController，天然无跨层依赖。
/// keepAlive: true；按房间 ProviderScope override 隔离。
final class DuelShuffleNotifierProvider
    extends $NotifierProvider<DuelShuffleNotifier, DuelShuffleState> {
  /// 洗切**内容**的 Notifier：谁洗了哪个卡组、第几次、翻开了哪些卡。
  ///
  /// 与动效分工：粒子/抖动的 tick 仍在 [DuelEffectNotifier]（纯表现），
  /// 本类只记事实——与 MSG_DRAW「卡内容归 board、抽卡动画归 effect」同构。
  /// 因此本类不读 board，也不需要 myController，天然无跨层依赖。
  /// keepAlive: true；按房间 ProviderScope override 隔离。
  DuelShuffleNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'duelShuffleProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$duelShuffleNotifierHash();

  @$internal
  @override
  DuelShuffleNotifier create() => DuelShuffleNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DuelShuffleState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DuelShuffleState>(value),
    );
  }
}

String _$duelShuffleNotifierHash() =>
    r'455e019bf74e2fa2d5d2b1fd6ec4e9de5fbae0b7';

/// 洗切**内容**的 Notifier：谁洗了哪个卡组、第几次、翻开了哪些卡。
///
/// 与动效分工：粒子/抖动的 tick 仍在 [DuelEffectNotifier]（纯表现），
/// 本类只记事实——与 MSG_DRAW「卡内容归 board、抽卡动画归 effect」同构。
/// 因此本类不读 board，也不需要 myController，天然无跨层依赖。
/// keepAlive: true；按房间 ProviderScope override 隔离。

abstract class _$DuelShuffleNotifier extends $Notifier<DuelShuffleState> {
  DuelShuffleState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<DuelShuffleState, DuelShuffleState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<DuelShuffleState, DuelShuffleState>,
              DuelShuffleState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
