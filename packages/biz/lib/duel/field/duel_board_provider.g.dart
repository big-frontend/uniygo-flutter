// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'duel_board_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// 场地事实的 Notifier：MSG_* 中「牌在哪、还剩几张、牌怎么动」的写逻辑。
///
/// 拆分自原 `DuelFieldNotifier`：跨 provider 的复合消息由
/// `DuelMessageRouter` 编排；场地卡派生出的召唤、抽卡、战斗、洗切与
/// 昵称表现事件也统一归本类，本类不写 LP / 阶段。
/// 卡信息缓存与战报（duelLogs）也归本类——两者都只落 board 字段，
/// 且被其它子 notifier 以「调用」方式复用（不是共享写入）。
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。

@ProviderFor(DuelBoardNotifier)
final duelBoardProvider = DuelBoardNotifierProvider._();

/// 场地事实的 Notifier：MSG_* 中「牌在哪、还剩几张、牌怎么动」的写逻辑。
///
/// 拆分自原 `DuelFieldNotifier`：跨 provider 的复合消息由
/// `DuelMessageRouter` 编排；场地卡派生出的召唤、抽卡、战斗、洗切与
/// 昵称表现事件也统一归本类，本类不写 LP / 阶段。
/// 卡信息缓存与战报（duelLogs）也归本类——两者都只落 board 字段，
/// 且被其它子 notifier 以「调用」方式复用（不是共享写入）。
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。
final class DuelBoardNotifierProvider
    extends $NotifierProvider<DuelBoardNotifier, DuelBoardState> {
  /// 场地事实的 Notifier：MSG_* 中「牌在哪、还剩几张、牌怎么动」的写逻辑。
  ///
  /// 拆分自原 `DuelFieldNotifier`：跨 provider 的复合消息由
  /// `DuelMessageRouter` 编排；场地卡派生出的召唤、抽卡、战斗、洗切与
  /// 昵称表现事件也统一归本类，本类不写 LP / 阶段。
  /// 卡信息缓存与战报（duelLogs）也归本类——两者都只落 board 字段，
  /// 且被其它子 notifier 以「调用」方式复用（不是共享写入）。
  /// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
  /// override 隔离。
  DuelBoardNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'duelBoardProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$duelBoardNotifierHash();

  @$internal
  @override
  DuelBoardNotifier create() => DuelBoardNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DuelBoardState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DuelBoardState>(value),
    );
  }
}

String _$duelBoardNotifierHash() => r'ba3b497841b2099a2de89eb3636a334e7ae2863a';

/// 场地事实的 Notifier：MSG_* 中「牌在哪、还剩几张、牌怎么动」的写逻辑。
///
/// 拆分自原 `DuelFieldNotifier`：跨 provider 的复合消息由
/// `DuelMessageRouter` 编排；场地卡派生出的召唤、抽卡、战斗、洗切与
/// 昵称表现事件也统一归本类，本类不写 LP / 阶段。
/// 卡信息缓存与战报（duelLogs）也归本类——两者都只落 board 字段，
/// 且被其它子 notifier 以「调用」方式复用（不是共享写入）。
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。

abstract class _$DuelBoardNotifier extends $Notifier<DuelBoardState> {
  DuelBoardState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<DuelBoardState, DuelBoardState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<DuelBoardState, DuelBoardState>,
              DuelBoardState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
