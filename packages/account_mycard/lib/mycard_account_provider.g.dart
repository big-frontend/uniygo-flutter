// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'mycard_account_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// 认证 API 客户端 Provider（无状态，可测试替换）。

@ProviderFor(myCardAuthService)
final myCardAuthServiceProvider = MyCardAuthServiceProvider._();

/// 认证 API 客户端 Provider（无状态，可测试替换）。

final class MyCardAuthServiceProvider
    extends
        $FunctionalProvider<
          MyCardAuthService,
          MyCardAuthService,
          MyCardAuthService
        >
    with $Provider<MyCardAuthService> {
  /// 认证 API 客户端 Provider（无状态，可测试替换）。
  MyCardAuthServiceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'myCardAuthServiceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$myCardAuthServiceHash();

  @$internal
  @override
  $ProviderElement<MyCardAuthService> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  MyCardAuthService create(Ref ref) {
    return myCardAuthService(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(MyCardAuthService value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<MyCardAuthService>(value),
    );
  }
}

String _$myCardAuthServiceHash() => r'e8154bce3d1757db4064f3bdc0d400354a58bd89';

/// MyCard 账号状态：状态为当前登录账号（未登录为 null），带
/// SharedPreferences 持久化。
///
/// build() 先返回未登录；随后异步读盘并覆盖 state。读盘完成前若已经
/// 登录/退出（用户操作），不再用旧持久化数据覆盖。

@ProviderFor(MyCardAccountNotifier)
final myCardAccountProvider = MyCardAccountNotifierProvider._();

/// MyCard 账号状态：状态为当前登录账号（未登录为 null），带
/// SharedPreferences 持久化。
///
/// build() 先返回未登录；随后异步读盘并覆盖 state。读盘完成前若已经
/// 登录/退出（用户操作），不再用旧持久化数据覆盖。
final class MyCardAccountNotifierProvider
    extends $NotifierProvider<MyCardAccountNotifier, MyCardAccount?> {
  /// MyCard 账号状态：状态为当前登录账号（未登录为 null），带
  /// SharedPreferences 持久化。
  ///
  /// build() 先返回未登录；随后异步读盘并覆盖 state。读盘完成前若已经
  /// 登录/退出（用户操作），不再用旧持久化数据覆盖。
  MyCardAccountNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'myCardAccountProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$myCardAccountNotifierHash();

  @$internal
  @override
  MyCardAccountNotifier create() => MyCardAccountNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(MyCardAccount? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<MyCardAccount?>(value),
    );
  }
}

String _$myCardAccountNotifierHash() =>
    r'f8e16b8ea567c5b3c689dfce3fa3b7ae60c2be9d';

/// MyCard 账号状态：状态为当前登录账号（未登录为 null），带
/// SharedPreferences 持久化。
///
/// build() 先返回未登录；随后异步读盘并覆盖 state。读盘完成前若已经
/// 登录/退出（用户操作），不再用旧持久化数据覆盖。

abstract class _$MyCardAccountNotifier extends $Notifier<MyCardAccount?> {
  MyCardAccount? build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<MyCardAccount?, MyCardAccount?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<MyCardAccount?, MyCardAccount?>,
              MyCardAccount?,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
