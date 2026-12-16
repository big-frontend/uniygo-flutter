// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'random_event_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// 随机判定事件的 Notifier。
///
/// keepAlive: true 与其它房间级 provider 一致；按房间 ProviderScope
/// override 隔离。

@ProviderFor(RandomEventNotifier)
final randomEventProvider = RandomEventNotifierProvider._();

/// 随机判定事件的 Notifier。
///
/// keepAlive: true 与其它房间级 provider 一致；按房间 ProviderScope
/// override 隔离。
final class RandomEventNotifierProvider
    extends $NotifierProvider<RandomEventNotifier, RandomEventState> {
  /// 随机判定事件的 Notifier。
  ///
  /// keepAlive: true 与其它房间级 provider 一致；按房间 ProviderScope
  /// override 隔离。
  RandomEventNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'randomEventProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$randomEventNotifierHash();

  @$internal
  @override
  RandomEventNotifier create() => RandomEventNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(RandomEventState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<RandomEventState>(value),
    );
  }
}

String _$randomEventNotifierHash() =>
    r'3b2fe23e188fcd49d316f4b4059d0521ebd0ee4a';

/// 随机判定事件的 Notifier。
///
/// keepAlive: true 与其它房间级 provider 一致；按房间 ProviderScope
/// override 隔离。

abstract class _$RandomEventNotifier extends $Notifier<RandomEventState> {
  RandomEventState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<RandomEventState, RandomEventState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<RandomEventState, RandomEventState>,
              RandomEventState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
