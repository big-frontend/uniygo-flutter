// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'select_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// 选择题面的 Notifier：持有全部 MSG_SELECT_* / MSG_SORT_CARD /
/// MSG_ANNOUNCE_CARD 的消息应用逻辑，以及 respond* 回包编码。
///
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。
///
/// 局内猜拳（MSG_ROCK_PAPER_SCISSORS）不在本类：出题/出拳/展示都在
/// RandomEventNotifier，出拳即收题面，也不参与本类的 MSG_RETRY 重开。

@ProviderFor(SelectNotifier)
final selectProvider = SelectNotifierProvider._();

/// 选择题面的 Notifier：持有全部 MSG_SELECT_* / MSG_SORT_CARD /
/// MSG_ANNOUNCE_CARD 的消息应用逻辑，以及 respond* 回包编码。
///
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。
///
/// 局内猜拳（MSG_ROCK_PAPER_SCISSORS）不在本类：出题/出拳/展示都在
/// RandomEventNotifier，出拳即收题面，也不参与本类的 MSG_RETRY 重开。
final class SelectNotifierProvider
    extends $NotifierProvider<SelectNotifier, SelectState> {
  /// 选择题面的 Notifier：持有全部 MSG_SELECT_* / MSG_SORT_CARD /
  /// MSG_ANNOUNCE_CARD 的消息应用逻辑，以及 respond* 回包编码。
  ///
  /// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
  /// override 隔离。
  ///
  /// 局内猜拳（MSG_ROCK_PAPER_SCISSORS）不在本类：出题/出拳/展示都在
  /// RandomEventNotifier，出拳即收题面，也不参与本类的 MSG_RETRY 重开。
  SelectNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'selectProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$selectNotifierHash();

  @$internal
  @override
  SelectNotifier create() => SelectNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SelectState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SelectState>(value),
    );
  }
}

String _$selectNotifierHash() => r'8556bbac95545b16cf8a1b6f05ae556df6a3615c';

/// 选择题面的 Notifier：持有全部 MSG_SELECT_* / MSG_SORT_CARD /
/// MSG_ANNOUNCE_CARD 的消息应用逻辑，以及 respond* 回包编码。
///
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。
///
/// 局内猜拳（MSG_ROCK_PAPER_SCISSORS）不在本类：出题/出拳/展示都在
/// RandomEventNotifier，出拳即收题面，也不参与本类的 MSG_RETRY 重开。

abstract class _$SelectNotifier extends $Notifier<SelectState> {
  SelectState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<SelectState, SelectState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<SelectState, SelectState>,
              SelectState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
