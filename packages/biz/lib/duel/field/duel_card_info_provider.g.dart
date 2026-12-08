// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'duel_card_info_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// 卡信息加载与缓存版本通知。
///
/// 加载成功后还会回填场上怪兽缺失的基础攻守——那一步写的是 board 字段，
/// 因此显式调用 duelBoardProvider.notifier.backfillBattleStats(info)，
/// 不把场地数据复制到本类。

@ProviderFor(DuelCardInfoNotifier)
final duelCardInfoProvider = DuelCardInfoNotifierProvider._();

/// 卡信息加载与缓存版本通知。
///
/// 加载成功后还会回填场上怪兽缺失的基础攻守——那一步写的是 board 字段，
/// 因此显式调用 duelBoardProvider.notifier.backfillBattleStats(info)，
/// 不把场地数据复制到本类。
final class DuelCardInfoNotifierProvider
    extends $NotifierProvider<DuelCardInfoNotifier, DuelCardInfoState> {
  /// 卡信息加载与缓存版本通知。
  ///
  /// 加载成功后还会回填场上怪兽缺失的基础攻守——那一步写的是 board 字段，
  /// 因此显式调用 duelBoardProvider.notifier.backfillBattleStats(info)，
  /// 不把场地数据复制到本类。
  DuelCardInfoNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'duelCardInfoProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$duelCardInfoNotifierHash();

  @$internal
  @override
  DuelCardInfoNotifier create() => DuelCardInfoNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DuelCardInfoState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DuelCardInfoState>(value),
    );
  }
}

String _$duelCardInfoNotifierHash() =>
    r'543fcf4a41cbb20860c00a1fd3107c780ac0e445';

/// 卡信息加载与缓存版本通知。
///
/// 加载成功后还会回填场上怪兽缺失的基础攻守——那一步写的是 board 字段，
/// 因此显式调用 duelBoardProvider.notifier.backfillBattleStats(info)，
/// 不把场地数据复制到本类。

abstract class _$DuelCardInfoNotifier extends $Notifier<DuelCardInfoState> {
  DuelCardInfoState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<DuelCardInfoState, DuelCardInfoState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<DuelCardInfoState, DuelCardInfoState>,
              DuelCardInfoState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
