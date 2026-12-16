// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'ygo_settings_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// 全局设置状态，带 SharedPreferences 持久化。
///
/// build() 先返回内存默认值，随后异步读盘并覆盖 state；
/// 读盘落定前的用户改动通过 copyWith 保留。
///
/// keepAlive: true 保持手写 NotifierProvider 语义（全局设置常驻）。

@ProviderFor(YgoSettingsNotifier)
final ygoSettingsProvider = YgoSettingsNotifierProvider._();

/// 全局设置状态，带 SharedPreferences 持久化。
///
/// build() 先返回内存默认值，随后异步读盘并覆盖 state；
/// 读盘落定前的用户改动通过 copyWith 保留。
///
/// keepAlive: true 保持手写 NotifierProvider 语义（全局设置常驻）。
final class YgoSettingsNotifierProvider
    extends $NotifierProvider<YgoSettingsNotifier, YgoSettingsState> {
  /// 全局设置状态，带 SharedPreferences 持久化。
  ///
  /// build() 先返回内存默认值，随后异步读盘并覆盖 state；
  /// 读盘落定前的用户改动通过 copyWith 保留。
  ///
  /// keepAlive: true 保持手写 NotifierProvider 语义（全局设置常驻）。
  YgoSettingsNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'ygoSettingsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$ygoSettingsNotifierHash();

  @$internal
  @override
  YgoSettingsNotifier create() => YgoSettingsNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(YgoSettingsState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<YgoSettingsState>(value),
    );
  }
}

String _$ygoSettingsNotifierHash() =>
    r'62c2384e3c432b09d55e777a2a5019a5ed78aac0';

/// 全局设置状态，带 SharedPreferences 持久化。
///
/// build() 先返回内存默认值，随后异步读盘并覆盖 state；
/// 读盘落定前的用户改动通过 copyWith 保留。
///
/// keepAlive: true 保持手写 NotifierProvider 语义（全局设置常驻）。

abstract class _$YgoSettingsNotifier extends $Notifier<YgoSettingsState> {
  YgoSettingsState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<YgoSettingsState, YgoSettingsState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<YgoSettingsState, YgoSettingsState>,
              YgoSettingsState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
