// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'inspector_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// 检视面板的 Notifier（卡片详情 + 多卡检查器）。
///
/// keepAlive: true 与其它房间级 provider 一致；按房间 ProviderScope
/// override 隔离。
///
/// 不声明 `dependencies`：本 provider 只做运行时 `ref.read`（让位时收掉
/// 战报层的提醒），与 DuelMessageRouter 同样的处理，避免把检视层绑死在
/// 生成器的依赖声明上。

@ProviderFor(InspectorNotifier)
final inspectorProvider = InspectorNotifierProvider._();

/// 检视面板的 Notifier（卡片详情 + 多卡检查器）。
///
/// keepAlive: true 与其它房间级 provider 一致；按房间 ProviderScope
/// override 隔离。
///
/// 不声明 `dependencies`：本 provider 只做运行时 `ref.read`（让位时收掉
/// 战报层的提醒），与 DuelMessageRouter 同样的处理，避免把检视层绑死在
/// 生成器的依赖声明上。
final class InspectorNotifierProvider
    extends $NotifierProvider<InspectorNotifier, InspectorState> {
  /// 检视面板的 Notifier（卡片详情 + 多卡检查器）。
  ///
  /// keepAlive: true 与其它房间级 provider 一致；按房间 ProviderScope
  /// override 隔离。
  ///
  /// 不声明 `dependencies`：本 provider 只做运行时 `ref.read`（让位时收掉
  /// 战报层的提醒），与 DuelMessageRouter 同样的处理，避免把检视层绑死在
  /// 生成器的依赖声明上。
  InspectorNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'inspectorProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$inspectorNotifierHash();

  @$internal
  @override
  InspectorNotifier create() => InspectorNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(InspectorState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<InspectorState>(value),
    );
  }
}

String _$inspectorNotifierHash() => r'065d4ff3e88ccdffdbef32899713edd50af0c560';

/// 检视面板的 Notifier（卡片详情 + 多卡检查器）。
///
/// keepAlive: true 与其它房间级 provider 一致；按房间 ProviderScope
/// override 隔离。
///
/// 不声明 `dependencies`：本 provider 只做运行时 `ref.read`（让位时收掉
/// 战报层的提醒），与 DuelMessageRouter 同样的处理，避免把检视层绑死在
/// 生成器的依赖声明上。

abstract class _$InspectorNotifier extends $Notifier<InspectorState> {
  InspectorState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<InspectorState, InspectorState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<InspectorState, InspectorState>,
              InspectorState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
