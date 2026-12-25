// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'my_decks_controller.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// 我的卡组（本地 ygo_deck_mycard + 云端 MDPro3）控制器。

@ProviderFor(MyDecksController)
final myDecksControllerProvider = MyDecksControllerProvider._();

/// 我的卡组（本地 ygo_deck_mycard + 云端 MDPro3）控制器。
final class MyDecksControllerProvider
    extends $NotifierProvider<MyDecksController, AsyncValue<MyDecksData>> {
  /// 我的卡组（本地 ygo_deck_mycard + 云端 MDPro3）控制器。
  MyDecksControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'myDecksControllerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$myDecksControllerHash();

  @$internal
  @override
  MyDecksController create() => MyDecksController();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AsyncValue<MyDecksData> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AsyncValue<MyDecksData>>(value),
    );
  }
}

String _$myDecksControllerHash() => r'ffdcf1b3aa29a5e691dec4c2a9b04f3dc40020f1';

/// 我的卡组（本地 ygo_deck_mycard + 云端 MDPro3）控制器。

abstract class _$MyDecksController extends $Notifier<AsyncValue<MyDecksData>> {
  AsyncValue<MyDecksData> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref as $Ref<AsyncValue<MyDecksData>, AsyncValue<MyDecksData>>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<MyDecksData>, AsyncValue<MyDecksData>>,
              AsyncValue<MyDecksData>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
