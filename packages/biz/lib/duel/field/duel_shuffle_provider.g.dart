// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'duel_shuffle_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// 洗切状态 Notifier：谁洗了哪个卡组、第几次、换过哪些卡位，并推进播放层
/// 用于 diff 的计数/触发方。
/// keepAlive: true；按房间 ProviderScope override 隔离。

@ProviderFor(DuelShuffleNotifier)
final duelShuffleProvider = DuelShuffleNotifierProvider._();

/// 洗切状态 Notifier：谁洗了哪个卡组、第几次、换过哪些卡位，并推进播放层
/// 用于 diff 的计数/触发方。
/// keepAlive: true；按房间 ProviderScope override 隔离。
final class DuelShuffleNotifierProvider
    extends $NotifierProvider<DuelShuffleNotifier, DuelShuffleState> {
  /// 洗切状态 Notifier：谁洗了哪个卡组、第几次、换过哪些卡位，并推进播放层
  /// 用于 diff 的计数/触发方。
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
    r'f673254035338067d95c381e2877bf753a3ef9af';

/// 洗切状态 Notifier：谁洗了哪个卡组、第几次、换过哪些卡位，并推进播放层
/// 用于 diff 的计数/触发方。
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
