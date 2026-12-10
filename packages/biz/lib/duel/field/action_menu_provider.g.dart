// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'action_menu_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// 菜单开合的唯一真相。
///
/// 只写「开着哪个 + 锚在哪」；条目由本文件下半部分的派生 provider 计算。
/// keepAlive: true 与其它房间级 provider 一致；按房间 ProviderScope override
/// 隔离。

@ProviderFor(ActionMenuNotifier)
final actionMenuProvider = ActionMenuNotifierProvider._();

/// 菜单开合的唯一真相。
///
/// 只写「开着哪个 + 锚在哪」；条目由本文件下半部分的派生 provider 计算。
/// keepAlive: true 与其它房间级 provider 一致；按房间 ProviderScope override
/// 隔离。
final class ActionMenuNotifierProvider
    extends $NotifierProvider<ActionMenuNotifier, OpenMenu?> {
  /// 菜单开合的唯一真相。
  ///
  /// 只写「开着哪个 + 锚在哪」；条目由本文件下半部分的派生 provider 计算。
  /// keepAlive: true 与其它房间级 provider 一致；按房间 ProviderScope override
  /// 隔离。
  ActionMenuNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'actionMenuProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$actionMenuNotifierHash();

  @$internal
  @override
  ActionMenuNotifier create() => ActionMenuNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(OpenMenu? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<OpenMenu?>(value),
    );
  }
}

String _$actionMenuNotifierHash() =>
    r'a5c7aae2e852e62f34e4350e0e631234599c8d8a';

/// 菜单开合的唯一真相。
///
/// 只写「开着哪个 + 锚在哪」；条目由本文件下半部分的派生 provider 计算。
/// keepAlive: true 与其它房间级 provider 一致；按房间 ProviderScope override
/// 隔离。

abstract class _$ActionMenuNotifier extends $Notifier<OpenMenu?> {
  OpenMenu? build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<OpenMenu?, OpenMenu?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<OpenMenu?, OpenMenu?>,
              OpenMenu?,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
