// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'duel_log_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// 战报 Notifier：只负责追加/清空，不参与任何对局判定。

@ProviderFor(DuelLogNotifier)
final duelLogProvider = DuelLogNotifierProvider._();

/// 战报 Notifier：只负责追加/清空，不参与任何对局判定。
final class DuelLogNotifierProvider
    extends $NotifierProvider<DuelLogNotifier, DuelLogState> {
  /// 战报 Notifier：只负责追加/清空，不参与任何对局判定。
  DuelLogNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'duelLogProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$duelLogNotifierHash();

  @$internal
  @override
  DuelLogNotifier create() => DuelLogNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DuelLogState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DuelLogState>(value),
    );
  }
}

String _$duelLogNotifierHash() => r'1769d1d7db7a636674af299b755ec2e9cd9d9ede';

/// 战报 Notifier：只负责追加/清空，不参与任何对局判定。

abstract class _$DuelLogNotifier extends $Notifier<DuelLogState> {
  DuelLogState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<DuelLogState, DuelLogState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<DuelLogState, DuelLogState>,
              DuelLogState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
