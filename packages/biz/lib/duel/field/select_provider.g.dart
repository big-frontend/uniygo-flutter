// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'select_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// 选择窗口的 Notifier：持有全部 MSG_SELECT_* / MSG_SORT_CARD /
/// MSG_ANNOUNCE_CARD 的消息应用逻辑，以及 respond* 回包编码。
///
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。

@ProviderFor(SelectNotifier)
final selectProvider = SelectNotifierProvider._();

/// 选择窗口的 Notifier：持有全部 MSG_SELECT_* / MSG_SORT_CARD /
/// MSG_ANNOUNCE_CARD 的消息应用逻辑，以及 respond* 回包编码。
///
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。
final class SelectNotifierProvider
    extends $NotifierProvider<SelectNotifier, SelectState> {
  /// 选择窗口的 Notifier：持有全部 MSG_SELECT_* / MSG_SORT_CARD /
  /// MSG_ANNOUNCE_CARD 的消息应用逻辑，以及 respond* 回包编码。
  ///
  /// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
  /// override 隔离。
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

String _$selectNotifierHash() => r'7fd5ac8dfdd71938910ef6ac3bb41c1f1c73f286';

/// 选择窗口的 Notifier：持有全部 MSG_SELECT_* / MSG_SORT_CARD /
/// MSG_ANNOUNCE_CARD 的消息应用逻辑，以及 respond* 回包编码。
///
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。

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
