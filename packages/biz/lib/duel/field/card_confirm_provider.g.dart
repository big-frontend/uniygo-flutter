// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'card_confirm_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// 卡片确认的 Notifier：持有确认呈现逻辑与自动消退计时器。
///
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。
///
/// 确认面板是**队列**而非单槽位：连续多条确认消息（连锁中多次展示卡）
/// 时，新面板在 [_panelQueue] 排队，用户关闭当前面板后自动接续展示，
/// 不再出现「未确认的面板被最新面板直接覆盖」。

@ProviderFor(CardConfirmNotifier)
final cardConfirmProvider = CardConfirmNotifierProvider._();

/// 卡片确认的 Notifier：持有确认呈现逻辑与自动消退计时器。
///
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。
///
/// 确认面板是**队列**而非单槽位：连续多条确认消息（连锁中多次展示卡）
/// 时，新面板在 [_panelQueue] 排队，用户关闭当前面板后自动接续展示，
/// 不再出现「未确认的面板被最新面板直接覆盖」。
final class CardConfirmNotifierProvider
    extends $NotifierProvider<CardConfirmNotifier, CardConfirmState> {
  /// 卡片确认的 Notifier：持有确认呈现逻辑与自动消退计时器。
  ///
  /// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
  /// override 隔离。
  ///
  /// 确认面板是**队列**而非单槽位：连续多条确认消息（连锁中多次展示卡）
  /// 时，新面板在 [_panelQueue] 排队，用户关闭当前面板后自动接续展示，
  /// 不再出现「未确认的面板被最新面板直接覆盖」。
  CardConfirmNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'cardConfirmProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$cardConfirmNotifierHash();

  @$internal
  @override
  CardConfirmNotifier create() => CardConfirmNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(CardConfirmState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<CardConfirmState>(value),
    );
  }
}

String _$cardConfirmNotifierHash() =>
    r'025c240cf1b7aded79099141b6efe115cb18369c';

/// 卡片确认的 Notifier：持有确认呈现逻辑与自动消退计时器。
///
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。
///
/// 确认面板是**队列**而非单槽位：连续多条确认消息（连锁中多次展示卡）
/// 时，新面板在 [_panelQueue] 排队，用户关闭当前面板后自动接续展示，
/// 不再出现「未确认的面板被最新面板直接覆盖」。

abstract class _$CardConfirmNotifier extends $Notifier<CardConfirmState> {
  CardConfirmState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<CardConfirmState, CardConfirmState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<CardConfirmState, CardConfirmState>,
              CardConfirmState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
