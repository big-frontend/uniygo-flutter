import 'package:biz/widgets/duel_session.dart';
import 'dart:async';
import 'dart:developer' as console;

import 'package:biz/duel/states/select_state.dart';
import 'package:biz/service_providers.dart';
import 'package:biz/route.dart';
import 'package:biz/replay/duel_recording.dart';
import 'package:biz/replay/duel_recording_store.dart';
import 'package:biz/duel/chat/duel_chat_provider.dart';
import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/duel/room/duel_wakelock.dart';
import 'package:biz/duel/room/lobby_resume.dart';
import 'package:biz/duel/states/duel_room_state.dart';
import 'package:biz/replay/replay_duel_service.dart';
import 'package:biz/replay/replay_playback.dart';
import 'package:biz/duel/field/card_confirm_provider.dart';
import 'package:biz/duel/field/duel_attack_provider.dart';
import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/duel/field/duel_chain_provider.dart';
import 'package:biz/duel/field/duel_lp_provider.dart';
import 'package:biz/duel/field/duel_shuffle_provider.dart';
import 'package:biz/duel/field/duel_status_provider.dart';
import 'package:biz/duel/field/duel_log_provider.dart';
import 'package:biz/duel/field/duel_message_router.dart';
import 'package:biz/duel/field/inspector_provider.dart';
import 'package:biz/duel/field/select_provider.dart';
import 'package:duel_room1/widgets/duel_tools/duel_room_tools.dart';
import 'package:duelink/duelink.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:duel_room1/end/end_page.dart';
import 'package:duel_room1/field/duel_field_page.dart';
import 'package:duel_room1/hand/hand_page.dart';
import 'package:duel_room1/loading/duel_field_loading_page.dart';
import 'package:duel_room1/lobby/lobby_page.dart';
import 'package:duel_room1/widgets/duel_shortcuts.dart';
import 'package:duel_room1/side_decking/side_decking_page.dart';
import 'package:duel_room1/tab.dart';
import 'package:duel_room1/turn/turn_page.dart';
import 'package:duel_room1/theme/duel_theme.dart';
import 'package:duel_room1/duel_room_layout.dart';
import 'package:duel_room1/replay/replay_controls_overlay.dart';
import 'duel_room_exit.dart';

class DuelResultDismissal {
  Object? _dismissedResult;

  Map<String, Object?>? effective(Map<String, Object?>? result) =>
      identical(result, _dismissedResult) ? null : result;

  void dismiss(Map<String, Object?> result) => _dismissedResult = result;
}

/// 决斗房间入口：每次进房创建独立的 [ProviderScope]，
/// 房间/对局/聊天状态随页面销毁自动回收（替代旧版的全局单例 +
/// 手动 reset）。宿主路由无需任何 Provider 装配。
///
/// scope 以 [duelRoomServiceContainer] 为 parent：服务 provider
/// （duelService/dataService/ygoSoundService）未在本 scope override，
/// 解析上溯到应用级容器，保持单例；下列房间级 provider 在此 override，
/// 保证每次进房都是全新状态、随 scope 销毁自动 dispose。
class DuelRoomPage extends StatelessWidget {
  const DuelRoomPage({
    super.key,
    required this.args,
    this.replayPlayback,
    this.replayService,
    this.onRestartReplay,
  });

  /// 建房/匹配参数快照，经路由 extra 传入（uri / 密码 / 用户名 / 房名等）。
  final Map<String, Object?> args;

  /// 非空时为离线录像回放：不连接服务器，由 [replayService] 投递录制消息。
  final ReplayPlayback? replayPlayback;
  final ReplayDuelService? replayService;
  final VoidCallback? onRestartReplay;

  @override
  Widget build(BuildContext context) {
    // Riverpod 3.0：ProviderScope.parent 已移除。改用
    // UncontrolledProviderScope 把应用级容器暴露到 widget 树，内层
    // ProviderScope 自动沿树向上链接它作为 parent——服务 provider
    // 保持应用级单例，房间/对局状态仍在房间 scope 内重建。
    return DuelSession(
      args: args,
      builder: (lifetime) => UncontrolledProviderScope(
        container: duelRoomServiceContainer,
        child: ProviderScope(
          overrides: [
            if (replayService != null)
              duelServiceProvider.overrideWithValue(replayService!),
            duelRoomProvider.overrideWith(DuelRoomNotifier.new),
            duelChatProvider.overrideWith(DuelChatNotifier.new),
            // 战场四个子状态在房间 scope 内重建（不 override 会解析到 parent
            // 容器变成跨房间单例）；协调器读取子状态并负责流订阅回收。
            // 四个子 provider 都是 keepAlive 手写 Notifier，各自按房间
            // scope 覆盖，等价原单体 duelFieldProvider 的一次覆盖。
            duelBoardProvider.overrideWith(DuelBoardNotifier.new),
            duelAttackProvider.overrideWith(DuelAttackNotifier.new),
            duelStatusProvider.overrideWith(DuelStatusNotifier.new),
            duelLpProvider.overrideWith(DuelLpNotifier.new),
            duelShuffleProvider.overrideWith(DuelShuffleNotifier.new),
            duelChainProvider.overrideWith(DuelChainNotifier.new),
            // 战报是独立的纯展示状态，同样按房间 scope 重建。
            duelLogProvider.overrideWith(DuelLogNotifier.new),
            selectProvider.overrideWith(SelectNotifier.new),
            cardConfirmProvider.overrideWith(CardConfirmNotifier.new),
            inspectorProvider.overrideWith(InspectorNotifier.new),
            duelMessageRouterProvider.overrideWith(DuelMessageRouter.new),
            // 连接生命周期钩子必须在房间 scope 内实例化：它只 watch 应用级
            // duelServiceProvider，不 override 会解析到根容器，onDispose 只在
            // 应用退出时触发，房间 scope 销毁时断连兜底失效。
            roomConnectionLifetimeProvider.overrideWith(lifetime),
          ],
          child: Theme(
            data: DuelTheme.roomTheme(Theme.of(context)),
            child: _DuelRoomView(
              args: args,
              replayPlayback: replayPlayback,
              replayService: replayService,
              onRestartReplay: onRestartReplay,
            ),
          ),
        ),
      ),
    );
  }
}

class _DuelRoomView extends ConsumerStatefulWidget {
  const _DuelRoomView({
    required this.args,
    this.replayPlayback,
    this.replayService,
    this.onRestartReplay,
  });

  final Map<String, Object?> args;
  final ReplayPlayback? replayPlayback;
  final ReplayDuelService? replayService;
  final VoidCallback? onRestartReplay;

  @override
  ConsumerState<_DuelRoomView> createState() => _DuelRoomViewState();
}

class _DuelRoomViewState extends ConsumerState<_DuelRoomView>
    with SingleTickerProviderStateMixin {
  final DuelResultDismissal _resultDismissal = DuelResultDismissal();

  late final TabController _tabController = TabController(
    length: DuelRoomTab.values.length,
    vsync: this,
    animationDuration: Duration.zero,
  );

  bool _fieldReady = false;
  int _handEpoch = 0;

  /// 场地锚点（棋盘右缘 / 回合轨道）优先来自对局页上报，未上报时按相机公式推算。
  ({double boardRight, Rect railRect})? _fieldHudAnchor;

  /// 对局页上报的棋盘右缘与回合轨道（含底板）屏幕矩形。
  void _handleFieldHudAnchor(double boardRight, Rect railRect) {
    final next = (boardRight: boardRight, railRect: railRect);
    if (_fieldHudAnchor == next || !mounted) return;
    setState(() => _fieldHudAnchor = next);
  }

  /// 工具条定位用：优先上报值；否则按 [DuelRoomLayoutSpec] 与相机同口径推算，
  /// 避免首帧工具条先落在右下角再跳到轨道旁。
  ({double boardRight, Rect railRect}) _resolveFieldHudAnchor(
    DuelRoomLayoutSpec layout,
  ) {
    final reported = _fieldHudAnchor;
    if (reported != null) return reported;
    return fieldHudAnchorForLayout(layout);
  }

  int _turnEpoch = 0;
  int _loadingEpoch = 0;
  Timer? _loadingFallbackTimer;

  /// 断连提醒弹窗是否展示中：弹窗弹出后若 MSG_WIN 才从节奏泵
  /// 消费到（服务端在关连接前的最后一个 TCP 段里发了结果），
  /// 需要关掉断连弹窗让结算弹窗展示。
  bool _disconnectDialogOpen = false;

  final _lobbyResume = LobbyResume();

  @override
  void initState() {
    super.initState();
    // 全应用已横屏（main.dart lockAppLandscape），房间无需单独锁方向。
    // 沉浸式由全局 system_ui.dart（启动/路由观察/前后台恢复）统一维护，
    // 页面不再单独设置 SystemChrome。
    _connect();
  }

  @override
  void dispose() {
    _lobbyResume.dispose();
    _loadingFallbackTimer?.cancel();
    _tabController.dispose();
    super.dispose();
  }

  void _finishLoading() {
    if (!mounted) return;
    _loadingFallbackTimer?.cancel();
    _loadingFallbackTimer = null;
    if (!_fieldReady) setState(() => _fieldReady = true);
    // 先让场地页挂载并订阅状态，再放开积压消息，避免首批动画只剩最终快照。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(duelMessageRouterProvider.notifier).resumeMessageConsumption();
    });
  }

  void _armLoadingFallback() {
    _loadingFallbackTimer?.cancel();
    _loadingFallbackTimer = Timer(const Duration(seconds: 8), _finishLoading);
  }

  void _handleStagePageTransition(RoomStage? previous, RoomStage next) {
    if (widget.replayPlayback != null) return;
    final enteringHand =
        next is RoomSelectingHand && previous is! RoomSelectingHand;
    final enteringTurn =
        next is RoomSelectingTurn && previous is! RoomSelectingTurn;
    final enteringLoading =
        (next is RoomStartDuel && previous is! RoomStartDuel) ||
        (next is RoomInDuel &&
            previous is! RoomStartDuel &&
            previous is! RoomInDuel);
    if (!enteringHand && !enteringTurn && !enteringLoading) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (enteringLoading) {
        ref.read(duelMessageRouterProvider.notifier).pauseMessageConsumption();
        _armLoadingFallback();
      }
      setState(() {
        if (enteringHand) _handEpoch++;
        if (enteringTurn) _turnEpoch++;
        if (enteringLoading) {
          _fieldReady = false;
          _loadingEpoch++;
        }
      });
    });
  }

  Future<void> _connect() async {
    if (widget.replayPlayback != null) {
      final router = ref.read(duelMessageRouterProvider.notifier);
      ref.read(duelRoomProvider.notifier).start();
      ref.read(duelChatProvider.notifier).start();
      router.start();
      _fieldReady = true;
      try {
        await widget.replayService!.connect(Uri.parse('replay://local'));
      } catch (e) {
        console.log('replay connect failed: $e');
      }
      return;
    }
    final args = widget.args;
    final uri = args['uri'] as Uri?;
    final username = args['username'] as String? ?? 'Guest';
    final password = args['serverPassword'] as String? ?? '';
    if (uri == null) {
      // 参数缺失：给用户可见的错误与退出路径，而不是静默返回卡在空房间页。
      _reportConnectError('房间参数缺失：未提供服务器地址');
      return;
    }

    final duelService = ref.read(duelServiceProvider);
    final roomId = args['roomId'] as String?;
    console.log('roomId=$roomId');
    // connect() 必须在流订阅之前调用，否则 DuelService 门面会把订阅
    // 路由到默认的 WebSocket 服务（而不是 AI/TCP 等目标协议）。
    try {
      await duelService.connect(uri);
    } catch (e) {
      if (!mounted) return;
      _reportConnectError('连接房间失败：$e');
      return;
    }
    if (!mounted) return;

    ref.read(duelRoomProvider.notifier).start();
    // 房间邀码：建房/进房链路带入（没有的房间类型为 null）。
    ref.read(duelRoomProvider.notifier)
      ..setRoomId(roomId)
      ..setRoomName(args['roomName'] as String?);
    ref.read(duelChatProvider.notifier).start();
    final router = ref.read(duelMessageRouterProvider.notifier);
    router.start();
    router.startRecording(roomName: args['roomName'] as String?);
    // 场地加载页完成前，决斗消息只入队不消费，避免召唤/抽卡表现抢跑。
    router.pauseMessageConsumption();

    duelService.setPlayerName(username);
    duelService.enterRoom(password);
  }

  Future<void> _openLatestReplay() async {
    DuelRecording? latest = lastCompletedDuelRecording.value;
    if (latest == null || !latest.finished) {
      final recordings = await ref.read(duelRecordingStoreProvider).list();
      if (!mounted) return;
      for (final item in recordings) {
        if (item.finished) {
          latest = item;
          break;
        }
      }
    }
    if (latest == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('本局录像尚未保存完成，请稍后重试')));
      return;
    }
    await context.push(Routes.replay, extra: latest);
  }

  /// 连接失败/参数缺失的统一处理：
  /// 1) 经房间 provider 的 errorMessage 渠道提示（复用现有 SnackBar 展示）；
  /// 2) 弹一个「回首页」对话框给用户退出路径，避免卡死在无连接的房间页。
  void _reportConnectError(String message) {
    ref.read(duelRoomProvider.notifier).setErrorText(message);
    // uri 缺失时本方法在 initState 同步触发，路由尚未就绪；
    // 对话框统一延后到帧之后再弹。错误本身已由 errorMessage 渠道提示。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('进入房间失败'),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                context.go('/');
              },
              child: const Text('回首页'),
            ),
          ],
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    // 连接生命周期钩子：无论以何种方式离开（系统返回、导航、被踢），
    // 房间 scope 销毁时兜底断开单例 duelService 的 socket，
    // 与 backHome 里的显式 disconnect 幂等共存。
    ref.watch(roomConnectionLifetimeProvider);
    // 房间玩家列表（日志文案中的玩家名）同步到对局状态。
    ref.listen(duelRoomProvider.select((s) => s.players), (prev, next) {
      ref.read(duelStatusProvider.notifier).syncPlayers(next);
    });
    // 服务器错误 → SnackBar。
    ref.listen(duelRoomProvider.select((s) => s.errorMessage), (prev, next) {
      if (next == null || next.isEmpty) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(next), backgroundColor: Colors.red.shade700),
      );
      ref.read(duelRoomProvider.notifier).clearError();
    });
    // 离开房间（RoomNotJoined）→ 回首页。
    // 统一走 leaveRoomAfterNotJoined：主动退出（backHome）触发断连时
    // 这里补做导航兜底（若主动退出方在断开期间被销毁，保证仍能离房）；
    // 服务器踢人/断连（未走 backHome）时负责完整离房流程。
    ref.listen(duelRoomProvider.select((s) => s.stage), (prev, next) {
      _handleStagePageTransition(prev, next);
      // 两种断开都要处理：主动离房/被踢（RoomNotJoined），以及
      // 服务端关闭连接/网络重置（RoomDisconnected，可重连）。
      if ((prev is! RoomNotJoined && next is RoomNotJoined) ||
          next is RoomDisconnected) {
        // MSG_WIN 可能还排在节奏泵队列里（观战/爆发积压，服务器在关
        // 连接前的最后一个 TCP 段才发结果）：hasPendingWin 把它算作
        // 已有结果，否则正常结算会被误判成意外断连。
        final router = ref.read(duelMessageRouterProvider.notifier);
        final hasResult =
            ref.read(duelStatusProvider).duelResult != null ||
            router.hasPendingWin;
        // 决斗刚结束就被断开（AI 对决的本地服务端在 MSG_WIN 后立即
        // 关连接）：停留展示结算弹窗，导航由其「返回首页」按钮触发。
        if (shouldHoldForDuelResult(
          prev: prev,
          next: next,
          hasDuelResult: hasResult,
        )) {
          // 同步静音排空泵积压：duelResult 立即落位，结算弹窗直接
          // 展示终局，不再播断连后的「鬼魂动画」。
          router.flushPendingMessages();
          return;
        }
        // 意外断连（对局中被服务器断开/网络重置）：停留并弹窗提醒，
        // 不再静默丢回首页；主动退出（isLeaving）维持直接导航。
        if (shouldPromptDisconnect(
          prev: prev,
          next: next,
          isLeaving: ref.read(duelRoomProvider.notifier).isLeaving,
          hasDuelResult: hasResult,
        )) {
          final recovery = _lobbyResume.shouldRecover(
            next,
            widget.args['uri'] as Uri?,
          );
          WidgetsBinding.instance.addPostFrameCallback((_) async {
            final retry = await recovery;
            if (!context.mounted || _disconnectDialogOpen) return;
            final notifier = ref.read(duelRoomProvider.notifier);
            bool stale() =>
                !context.mounted ||
                notifier.isLeaving ||
                !identical(ref.read(duelRoomProvider).stage, next) ||
                ref.read(duelStatusProvider).duelResult != null ||
                router.hasPendingWin;
            if (stale()) return;
            if (retry) {
              try {
                await notifier.recoverRoom();
              } catch (error) {
                console.log('后台返回重进房间失败: $error');
              }
              if (stale() || _disconnectDialogOpen) return;
            }
            _disconnectDialogOpen = true;
            showDisconnectDialog(
              context: context,
              ref: ref,
              // 只有 RoomDisconnected 能重连：RoomNotJoined 是主动离房
              // 或被踢，重进没有意义。
              canReconnect: next is RoomDisconnected,
              wasInDuel: next is RoomDisconnected && next.wasInDuel,
            ).whenComplete(() {
              _disconnectDialogOpen = false;
            });
          });
          return;
        }
        unawaited(leaveRoomAfterNotJoined(context, ref));
      }
    });
    // 断连弹窗弹出期间 MSG_WIN 才消费到（结果曾排在节奏泵队列里）：
    // 关掉断连弹窗，结算弹窗随之按既有 roundResult 逻辑挂载。
    ref.listen(duelStatusProvider.select((s) => s.duelResult), (prev, next) {
      if (next != null && _disconnectDialogOpen) {
        _disconnectDialogOpen = false;
        Navigator.of(context, rootNavigator: true).pop();
      }
    });
    final room = ref.watch(duelRoomProvider);
    if (widget.replayPlayback == null) watchDuelWakelock(ref, room.stage);
    final roundResult = ref.watch(
      duelStatusProvider.select((s) => s.duelResult),
    );
    final effectiveRoundResult = _resultDismissal.effective(roundResult);
    final stage = room.stage;
    final isInDuel = stage is RoomInDuel;
    final inNextDuel =
        stage is RoomStartDuel ||
        stage is RoomSelectingHand ||
        stage is RoomHandResult ||
        stage is RoomSelectingTurn ||
        isInDuel;
    final isReplay = widget.replayPlayback != null;
    final showResult = !isReplay && effectiveRoundResult != null && !inNextDuel;
    final tab = duelRoomTabFor(
      stage: stage,
      showResult: showResult,
      fieldReady: _fieldReady,
    );

    if (_tabController.index != tab.index) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _tabController.index == tab.index) return;
        _tabController.animateTo(tab.index);
      });
    }

    final tabView = TabBarView(
      controller: _tabController,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        tab == DuelRoomTab.lobby
            ? Material(
                color: DuelTheme.panelHigh,
                child: LobbyPage(
                  key: const PageStorageKey('duel-room1-lobby'),
                  roomId: widget.args['roomId'] as String?,
                  isAiRoom: widget.args['aiRoom'] == true,
                  serverHost: widget.args['uri'] is Uri
                      ? (widget.args['uri'] as Uri).host
                      : null,
                  serverPort: widget.args['uri'] is Uri
                      ? (widget.args['uri'] as Uri).port
                      : null,
                ),
              )
            : const SizedBox.shrink(),
        tab == DuelRoomTab.hand
            ? HandPage(key: ValueKey('duel-room1-hand-$_handEpoch'))
            : const SizedBox.shrink(),
        tab == DuelRoomTab.turn
            ? TurnPage(key: ValueKey('duel-room1-turn-$_turnEpoch'))
            : const SizedBox.shrink(),
        tab == DuelRoomTab.loading
            ? DuelFieldLoadingPage(
                key: ValueKey('duel-room1-loading-$_loadingEpoch'),
                onFinished: _finishLoading,
              )
            : const SizedBox.shrink(),
        tab == DuelRoomTab.field
            ? DuelFieldPage(
                room.players,
                key: const PageStorageKey('duel-room1-field'),
                isInDuel: isInDuel,
                onHudAnchorChanged: _handleFieldHudAnchor,
                toolsBuilder:
                    shouldShowDuelRoomTools(
                      stage: stage,
                      hasResult: showResult,
                      isLobby: false,
                    )
                    ? (context) {
                        final layout = DuelRoomLayout.of(context);
                        final anchor = _resolveFieldHudAnchor(layout);
                        return DuelRoomTools(
                          scale: layout.toolbarScale,
                          railRect: anchor.railRect,
                          boardRight: anchor.boardRight,
                          chainAnchor: fieldChainToolAnchor(
                            layout,
                            anchor.boardRight,
                            anchor.railRect,
                          ),
                          playing: tab == DuelRoomTab.field,
                          onSettings: () => context.push(Routes.settings),
                          replay: isReplay,
                          duelist: room.selfType.isDuelist,
                        );
                      }
                    : null,
              )
            : const SizedBox.shrink(),
        tab == DuelRoomTab.end && effectiveRoundResult != null
            ? DuelResultPage(
                key: const PageStorageKey('duel-room1-end'),
                result: effectiveRoundResult,
                onReplay: isReplay
                    ? null
                    : () => unawaited(_openLatestReplay()),
                onDismissed: () => setState(
                  () => _resultDismissal.dismiss(effectiveRoundResult),
                ),
              )
            : const SizedBox.shrink(),
        tab == DuelRoomTab.sideDecking
            ? const SideDeckingPage(
                key: PageStorageKey('duel-room1-side-decking'),
              )
            : const SizedBox.shrink(),
      ],
    );

    final content = Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(child: tabView),
        if (isReplay)
          Positioned.fill(
            child: ReplayControlsOverlay(
              playback: widget.replayPlayback!,
              onRestart: widget.onRestartReplay,
              onClose: () => Navigator.of(context).maybePop(),
            ),
          ),
      ],
    );
    final onBack = isReplay
        ? () => Navigator.of(context).maybePop()
        : () => backHomeDialog(
            context: context,
            ref: ref,
            title: '退出房间',
            content: '是否确认退出当前房间？',
          );
    return Scaffold(
      key: const ValueKey('duel-room-page'),
      backgroundColor: DuelTheme.background,
      body: DuelRoomViewport(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: DuelShortcuts(
                child: PopScope(
                  // 系统返回不直接弹出房间路由：先弹确认框，避免误触返回
                  // 直接离房（服务器仍占座）。确认退出走 backHomeDialog → backHome。
                  canPop: isReplay,
                  onPopInvokedWithResult: (didPop, _) {
                    if (didPop) return;
                    if (isReplay) return;
                    if (showResult) return;
                    // 对局中若正有模态选择窗口，返回键由模态自己处理（取消选择），
                    // 这里不再叠加房间退出确认。
                    final mode = ref.read(selectPromptModeProvider);
                    if (mode == SelectPromptMode.modal) return;
                    backHomeDialog(
                      context: context,
                      ref: ref,
                      title: '退出房间',
                      content: '是否确认退出当前房间？',
                    );
                  },
                  child: content,
                ),
              ),
            ),
            if (shouldShowDuelRoomBackButton(
              inMatch: backButtonHiddenForStage(stage),
              hasResult: showResult,
              // 观众不参与对局流程，任何进行中都保留退出房间的回退键。
              isSpectator: room.selfType == PlayerType.observer && !showResult,
            ))
              DuelRoomBackButton(onPressed: onBack),
          ],
        ),
      ),
    );
  }
}

/// 猜拳开始后（猜拳出拳 / 猜拳结果 / 选先后攻 / 决斗中）隐藏左上角回退按钮，
/// 避免在开局流程与对局中途误触退出确认；等候室、开局读条与换备阶段仍显示。
bool backButtonHiddenForStage(RoomStage stage) =>
    stage is RoomSelectingHand ||
    stage is RoomHandResult ||
    stage is RoomSelectingTurn ||
    stage is RoomInDuel;

/// 工具栏（设置/日志/聊天/托管）挂载条件：结算态、等候室与猜拳/选先后攻流程
/// 中隐藏；**决斗进行中显示**（竖排停靠在场地左侧，与右侧回合轨道一左一右）。
bool shouldShowDuelRoomTools({
  required RoomStage stage,
  required bool hasResult,
  required bool isLobby,
}) =>
    !hasResult &&
    !isLobby &&
    (stage is RoomInDuel ||
        (stage is! RoomSelectingHand &&
            stage is! RoomHandResult &&
            stage is! RoomSelectingTurn));

bool shouldShowDuelRoomBackButton({
  required bool inMatch,
  required bool hasResult,
  bool isSpectator = false,
}) => isSpectator || (!inMatch && !hasResult);

class DuelRoomBackButton extends StatelessWidget {
  const DuelRoomBackButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final layout = DuelRoomLayout.of(context);
    final s = layout.uiScale;
    return Positioned(
      left: layout.safePadding.left + layout.panelGap,
      top: layout.safePadding.top + layout.panelGap,
      child: Semantics(
        button: true,
        label: '退出房间',
        child: Tooltip(
          message: '退出房间',
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onPressed,
              borderRadius: BorderRadius.circular(22),
              child: SizedBox.square(
                key: const ValueKey('duel-room-back-button'),
                dimension: 44,
                child: Center(
                  child: Container(
                    width: 36 * s,
                    height: 36 * s,
                    decoration: BoxDecoration(
                      color: DuelTheme.panelGlass,
                      shape: BoxShape.circle,
                      border: Border.all(color: DuelTheme.brass),
                    ),
                    child: Icon(
                      Icons.arrow_back,
                      color: DuelTheme.gold,
                      size: 18 * s,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
