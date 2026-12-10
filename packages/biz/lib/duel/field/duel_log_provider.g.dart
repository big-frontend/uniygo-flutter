// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'duel_log_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// 战报 + 顶部提醒 Notifier。
///
/// 两者都是「服务端事件的只读呈现」，不参与任何对局判定：
/// - 战报：留痕，进抽屉可回看（[DuelLogState.logs]）；
/// - 提醒：瞬时报文，浮在场地顶部 2.4 秒自动消失（[DuelLogState.notice]）。
/// 提醒原本挂在 inspector（检视面板）上，但检视是「玩家自己打开的只读面板」，
/// 与「服务器推给我们的一条提示」不是一回事，故归位到本层。

@ProviderFor(DuelLogNotifier)
final duelLogProvider = DuelLogNotifierProvider._();

/// 战报 + 顶部提醒 Notifier。
///
/// 两者都是「服务端事件的只读呈现」，不参与任何对局判定：
/// - 战报：留痕，进抽屉可回看（[DuelLogState.logs]）；
/// - 提醒：瞬时报文，浮在场地顶部 2.4 秒自动消失（[DuelLogState.notice]）。
/// 提醒原本挂在 inspector（检视面板）上，但检视是「玩家自己打开的只读面板」，
/// 与「服务器推给我们的一条提示」不是一回事，故归位到本层。
final class DuelLogNotifierProvider
    extends $NotifierProvider<DuelLogNotifier, DuelLogState> {
  /// 战报 + 顶部提醒 Notifier。
  ///
  /// 两者都是「服务端事件的只读呈现」，不参与任何对局判定：
  /// - 战报：留痕，进抽屉可回看（[DuelLogState.logs]）；
  /// - 提醒：瞬时报文，浮在场地顶部 2.4 秒自动消失（[DuelLogState.notice]）。
  /// 提醒原本挂在 inspector（检视面板）上，但检视是「玩家自己打开的只读面板」，
  /// 与「服务器推给我们的一条提示」不是一回事，故归位到本层。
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

String _$duelLogNotifierHash() => r'e29fffbedf36b18748ce6753c1e27908d9406f4d';

/// 战报 + 顶部提醒 Notifier。
///
/// 两者都是「服务端事件的只读呈现」，不参与任何对局判定：
/// - 战报：留痕，进抽屉可回看（[DuelLogState.logs]）；
/// - 提醒：瞬时报文，浮在场地顶部 2.4 秒自动消失（[DuelLogState.notice]）。
/// 提醒原本挂在 inspector（检视面板）上，但检视是「玩家自己打开的只读面板」，
/// 与「服务器推给我们的一条提示」不是一回事，故归位到本层。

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
