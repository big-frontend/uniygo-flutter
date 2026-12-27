// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'duel_attack_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// 攻击会话 Notifier：独立管理攻击宣言 → 战斗结算 → 结束的生命周期。
///
/// 一场战斗只产生一条攻击会话：`MSG_ATTACK` 开启，`MSG_BATTLE` 更新数值，
/// 之后由攻击无效、参战怪兽离场、伤害步骤结束、战斗被打断或终局消息结束。
/// 表现层（2D 光束、3D 信息牌、音效等）订阅本状态并自行决定收尾动画；
/// 棋盘事实（卡在哪里、攻守数值）仍归 [DuelBoardNotifier]。
///
/// keepAlive: true；按房间 ProviderScope override 隔离。

@ProviderFor(DuelAttackNotifier)
final duelAttackProvider = DuelAttackNotifierProvider._();

/// 攻击会话 Notifier：独立管理攻击宣言 → 战斗结算 → 结束的生命周期。
///
/// 一场战斗只产生一条攻击会话：`MSG_ATTACK` 开启，`MSG_BATTLE` 更新数值，
/// 之后由攻击无效、参战怪兽离场、伤害步骤结束、战斗被打断或终局消息结束。
/// 表现层（2D 光束、3D 信息牌、音效等）订阅本状态并自行决定收尾动画；
/// 棋盘事实（卡在哪里、攻守数值）仍归 [DuelBoardNotifier]。
///
/// keepAlive: true；按房间 ProviderScope override 隔离。
final class DuelAttackNotifierProvider
    extends $NotifierProvider<DuelAttackNotifier, DuelAttackState> {
  /// 攻击会话 Notifier：独立管理攻击宣言 → 战斗结算 → 结束的生命周期。
  ///
  /// 一场战斗只产生一条攻击会话：`MSG_ATTACK` 开启，`MSG_BATTLE` 更新数值，
  /// 之后由攻击无效、参战怪兽离场、伤害步骤结束、战斗被打断或终局消息结束。
  /// 表现层（2D 光束、3D 信息牌、音效等）订阅本状态并自行决定收尾动画；
  /// 棋盘事实（卡在哪里、攻守数值）仍归 [DuelBoardNotifier]。
  ///
  /// keepAlive: true；按房间 ProviderScope override 隔离。
  DuelAttackNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'duelAttackProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$duelAttackNotifierHash();

  @$internal
  @override
  DuelAttackNotifier create() => DuelAttackNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DuelAttackState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DuelAttackState>(value),
    );
  }
}

String _$duelAttackNotifierHash() =>
    r'1178106dcdde2c4908874c32aef8bb62c9b8e42a';

/// 攻击会话 Notifier：独立管理攻击宣言 → 战斗结算 → 结束的生命周期。
///
/// 一场战斗只产生一条攻击会话：`MSG_ATTACK` 开启，`MSG_BATTLE` 更新数值，
/// 之后由攻击无效、参战怪兽离场、伤害步骤结束、战斗被打断或终局消息结束。
/// 表现层（2D 光束、3D 信息牌、音效等）订阅本状态并自行决定收尾动画；
/// 棋盘事实（卡在哪里、攻守数值）仍归 [DuelBoardNotifier]。
///
/// keepAlive: true；按房间 ProviderScope override 隔离。

abstract class _$DuelAttackNotifier extends $Notifier<DuelAttackState> {
  DuelAttackState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<DuelAttackState, DuelAttackState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<DuelAttackState, DuelAttackState>,
              DuelAttackState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
