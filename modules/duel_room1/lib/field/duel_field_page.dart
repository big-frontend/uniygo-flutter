import 'dart:async';
import 'dart:math' as math;

import 'package:biz/service_providers.dart';
import 'package:biz/replay/replay_duel_service.dart';
import 'package:biz/ygo_sound_service.dart';
import 'package:biz/duel/states/playmat_anchor_data.dart';
import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/duel/field/card_confirm_provider.dart';
import 'package:biz/duel/field/duel_card_info_provider.dart';
import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/duel/states/duel_board_state.dart';
import 'package:biz/util/action_resolve.dart';
import 'package:biz/duel/field/action_menu_provider.dart';
import 'package:biz/duel/field/duel_status_provider.dart';
import 'package:biz/duel/states/duel_status_state.dart';
import 'package:biz/duel/field/inspector_provider.dart';
import 'package:biz/duel/field/random_event_provider.dart';
import 'package:biz/duel/field/duel_log_provider.dart';
import 'package:biz/duel/field/select_provider.dart';
import 'package:biz/widgets/notice_toast.dart';
import 'package:biz/widgets/random_event_overlay.dart';
import 'package:biz/duel/states/field_card.dart';
import 'package:biz/util/field_zone_key.dart';
import 'package:duelink/duelink.dart';
import 'package:biz/duel/states/playmat_resolved_action.dart';
import 'package:duel_room1/field/widgets/confirm/duel_confirm_dialog.dart';
import 'package:duel_room1/field/duel_select_prompt.dart';
import 'package:flame_riverpod/flame_riverpod.dart';
import 'package:resource_data/card_info.dart' as pkg;
import 'package:flutter/material.dart';
import 'package:flutter_portal/flutter_portal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:duel_room1/field/components/player_status/player_status_layout.dart';
import 'package:duel_room1/field/util/duel_field_layout.dart';
import 'package:duel_room1/field/util/camera_viewport_layout.dart';
import 'package:flame/components.dart' show Vector2;

import 'package:duel_room1/field/duel_field_game.dart';
import 'package:duel_room1/field/components/phase_rail/phase_rail_layout.dart';
import 'package:biz/widgets/card_detail_inspector.dart';
import 'package:duel_room1/field/widgets/inspector/card_detail_layout.dart';
import 'package:duel_room1/field/widgets/inspector/multi_card_inspector.dart';
import 'package:duel_room1/field/widgets/menus/duel_field_popover_layout.dart';
import 'package:duel_room1/field/widgets/menus/action_menu.dart';
import 'package:duel_room1/field/widgets/menus/action_popover.dart';
import 'package:duel_room1/field/widgets/turn_order_hint.dart';
import 'package:duel_room1/field/widgets/phase_banner.dart';
import 'package:duel_room1/duel_room_exit.dart';
import 'package:duel_room1/duel_room_layout.dart';

import 'package:biz/duel/states/select_state.dart';
import 'package:duel_room1/theme/duel_theme.dart';

/// 决斗场地页：负责 biz/duel Provider 接线、Flame 游戏生命周期与整体布局。
///
/// Riverpod 版（对照 duel_room2 的 field/duel_field_page.dart）：
/// - 状态读取从 `context.watch<DuelFieldStore>()` 改为直连 watch 四个子状态
///   provider（duelField / selectWindow / cardConfirm / fieldOverlay），
///   任一变更即重建，语义等价原 ChangeNotifier 的全量 notifyListeners；
///   写单状态直连对应 Notifier；服务器消息由 DuelMessageRouter 分发，
///   跨状态的本地交互与菜单派生逻辑直接内联在本页；
/// - 先后攻提示从手动 addListener 兜底改为 `ref.listen(isFirstTurn)`；
/// - 与 duel_room2 的差异：场地用自绘 Flame 渲染（room1 的存在意义）。
///   [DuelFieldGame] 自己经 listenManual 订阅各子状态并直接刷新组件，
///   Flame component 不直接 watch，渲染循环与 Riverpod 解耦；
///   Flame 侧槽位组件布局期一次建好，状态变化只原地更新内容。
///
/// 选择/检视/菜单等交互状态由四个子状态持有；弹层几何计算见
/// duel_field_popover_layout.dart。
class DuelFieldPage extends ConsumerStatefulWidget {
  final List<PlayerInfo> players;

  /// 是否展示对局 HUD（顶栏/手牌/日志抽屉/选择弹层等）。
  ///
  /// 场地页自进房起常驻挂载作为全屏背景（见 duel_room_page.dart）；
  /// 非对局阶段传 false，仅渲染 Flame 场地、隐藏全部 HUD
  /// （对齐 godot：duel_ui 决斗开始才显示）。
  final bool isInDuel;

  /// 对局页上报 HUD 锚点（棋盘右缘、回合轨道屏幕矩形）供房间级工具条贴靠。
  final void Function(double boardRight, Rect railRect)? onHudAnchorChanged;

  const DuelFieldPage(
    this.players, {
    super.key,
    this.isInDuel = true,
    this.onHudAnchorChanged,
  });

  @override
  ConsumerState<DuelFieldPage> createState() => _DuelFieldPageState();
}

class _DuelFieldPageState extends ConsumerState<DuelFieldPage> {
  DuelRoomLayoutSpec? _layoutSpec;

  DuelRoomLayoutSpec get _layout => _layoutSpec ?? DuelRoomLayout.of(context);

  DuelFieldGame? _flameGame;
  final _gameWidgetKey =
      GlobalKey<RiverpodAwareGameWidgetState<DuelFieldGame>>();
  PlaymatAnchorData? _fieldAnchors;

  /// 最近一次上报给房间页的 HUD 锚点，避免同值重复 setState。
  ({double boardRight, Rect railRect})? _lastHudAnchor;

  // 先后攻提示：进入场地页时居中短暂展示一次。
  bool _showTurnOrderHint = false;
  bool _isFirstTurn = false;

  /// 当前要播的阶段过场（MSG_NEW_PHASE / status.phase 变化触发）。
  DuelPhase? _bannerPhase;
  Timer? _bannerTimer;

  // 战场四个子状态 + 跨状态控制器的便捷访问；读取经 ref.read，
  // 重建由 build 里的 ref.watch / initState 的订阅驱动。
  //
  // 拆分后不再有单体 DuelFieldState：读哪个字段就取哪个子状态
  // （board=场地事实 / hud=LP·阶段·计时 / effect=表现事件 / chain=连锁）。
  DuelBoardState get _board => ref.read(duelBoardProvider);

  DuelStatusState get _status => ref.read(duelStatusProvider);

  SelectState get _select => ref.read(selectProvider);

  /// 卡信息缓存（getCardInfo / ensureCardInfo）与战报归 board 子 notifier。
  DuelBoardNotifier get _boardN => ref.read(duelBoardProvider.notifier);

  /// 卡信息加载/缓存另立 provider。
  DuelCardInfoNotifier get _cardInfoN =>
      ref.read(duelCardInfoProvider.notifier);

  SelectNotifier get _selectN => ref.read(selectProvider.notifier);

  InspectorNotifier get _overlayN => ref.read(inspectorProvider.notifier);

  YgoSoundService get _sound => ref.read(ygoSoundServiceProvider);

  bool get _isReplay => ref.read(duelServiceProvider) is ReplayDuelService;
  bool get _canAct =>
      !_isReplay && ref.read(duelRoomProvider).selfType.isDuelist;

  @override
  void initState() {
    super.initState();
    _scheduleTurnOrderHint();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final spec = DuelRoomLayout.of(context);
    if (_layoutSpec == spec) return;
    _layoutSpec = spec;
    _flameGame?.setLayoutSpec(spec);
    _reportHudAnchor();
  }

  @override
  void didUpdateWidget(covariant DuelFieldPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.players != widget.players) {
      _flameGame?.updatePlayers(widget.players);
    }
    if (oldWidget.isInDuel == widget.isInDuel) return;
    // 手牌栏可见性跟随 HUD（猜拳/等待阶段场地页仅作背景）。
    _flameGame?.setHandBarsVisible(widget.isInDuel);
    // HUD 由隐藏转为可见（如猜拳结果最短停留结束进入对局）时，
    // 补播停留期间排队但未能播放的抽卡/发牌动画（双方各自补播）。
    if (widget.isInDuel) {
      _flameGame?.resumePendingDrawFlights();
    }
  }

  @override
  void dispose() {
    _bannerTimer?.cancel();
    super.dispose();
  }

  /// 播一次阶段过场；只在阶段变化且处于对局中时触发。
  void _playBanner(DuelPhase phase) {
    if (!mounted || phase == DuelPhase.idle) return;
    _bannerTimer?.cancel();
    setState(() => _bannerPhase = phase);
    _bannerTimer = Timer(PhaseBanner.duration, () {
      if (!mounted) return;
      setState(() => _bannerPhase = null);
    });
  }

  /// 进入场地页后读取先后攻信息，居中弹出一次提示。
  /// 观战者不提示；信息尚未到达时由 build 中的 `ref.listen(isFirstTurn)`
  /// 在值到达后兜底触发（替代旧版的手动 addListener）。
  void _scheduleTurnOrderHint() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final room = ref.read(duelRoomProvider);
      if (room.selfType == PlayerType.observer) return;
      final isFirst = room.isFirstTurn;
      if (isFirst != null) {
        _revealTurnOrderHint(isFirst);
      }
    });
  }

  void _revealTurnOrderHint(bool isFirst) {
    if (!mounted || _showTurnOrderHint) return;
    _isFirstTurn = isFirst;
    ref.read(ygoSoundServiceProvider).playTurnHint();
    setState(() => _showTurnOrderHint = true);
  }

  // ---- Flame 场地 ----

  /// PhaseLamp 可点击的完整条件：
  /// 1. 当前是己方回合（对方回合不能点）
  /// 2. 当前窗口下有可用阶段动作
  ///
  /// 用 ref.read 而非 ref.watch：本方法也会被 Flame 侧的
  /// isPhaseLampEnabled 回调（build 之外）调用。
  bool _canTapPhaseLamp() =>
      _canAct &&
      _status.currentPlayer == _board.myController &&
      ref.read(phaseActionsProvider).isNotEmpty;

  /// 投降按钮（阶段轨道顶端）可用性：对局进行中且非观战。
  /// 用 ref.read：会被 Flame 侧 isSurrenderEnabled 回调在 build 外调用。
  bool _canSurrender() =>
      !_isReplay &&
      _status.duelResult == null &&
      ref.read(duelRoomProvider).selfType.isDuelist;

  /// 投降按钮点击：确认弹窗 → surrender()；不导航，结算由 MSG_WIN 接管。
  void _handleSurrenderTap() {
    if (!_canSurrender()) return;
    showSurrenderConfirmDialog(context: context, ref: ref);
  }

  DuelFieldGame _ensureFlameGame() {
    final existing = _flameGame;
    if (existing != null) return existing;
    final game = DuelFieldGame(
      players: widget.players,
      listenProviders: true,
      contextMenuEnabled: true,
    );
    game
      ..onCardSelect = handleFieldCardTap
      ..onZoneInspect = handleZoneInspect
      ..onPhaseLampTap = togglePhaseMenu
      ..isPhaseLampEnabled = _canTapPhaseLamp
      ..onSurrenderTap = _handleSurrenderTap
      ..isSurrenderEnabled = _canSurrender
      ..onPlaceSlotTap = (key) {
        if (_canAct) _selectN.respondSelectPlaceKey(key);
      }
      ..onHandCardTap = handleHandCardTap
      ..onHandCardSecondaryTap = handleHandCardSecondaryTap
      ..onHandCardLongPress = (_, code) {
        inspectCard(code);
      }
      ..onFieldCardSecondaryTap = handleFieldCardSecondaryTap
      ..onAnchorsChanged = _handleAnchorsChanged;
    _flameGame = game;
    // 手牌栏可见性随页面状态初始化（后续变化由 didUpdateWidget 推送）。
    game.setFieldVisible(widget.isInDuel);
    game.setHandBarsVisible(widget.isInDuel);
    game.setLayoutSpec(_layout);
    return game;
  }

  void _handleAnchorsChanged(PlaymatAnchorData anchors) {
    if (!mounted || _fieldAnchors?.signature == anchors.signature) {
      return;
    }
    _fieldAnchors = anchors;
    _reportHudAnchor();
    // Defer setState to post-frame: onGameResize may fire during Flame's
    // LayoutBuilder build, and calling setState during build is forbidden.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  /// 把棋盘右缘与回合轨道矩形上报给房间级工具条（同口径见 `DuelFieldAnchorMixin`）。
  void _reportHudAnchor() {
    final callback = widget.onHudAnchorChanged;
    final anchors = _fieldAnchors;
    final game = _flameGame;
    if (callback == null || anchors == null || game == null) return;
    final boardRight = game
        .worldToWidget(
          Vector2(DuelFieldLayout.boardHalfWidth + game.columnExtension, 0),
        )
        .dx;
    final next = (boardRight: boardRight, railRect: anchors.phaseLampRect);
    if (_lastHudAnchor == next) return;
    _lastHudAnchor = next;
    callback(next.boardRight, next.railRect);
  }

  // ---- 视图数据与锚点 ----

  Rect _phaseLampRect(Size viewport) {
    final anchors = _fieldAnchors;
    if (anchors != null) {
      return anchors.phaseLampRect;
    }
    // anchors 未就绪时的兜底：右侧垂直阶段轨道（PhaseRailLayout）的
    // 近似位置——视口右缘外 6%、垂直居中。
    return Rect.fromCenter(
      center: Offset(viewport.width * 0.94, viewport.height * 0.5),
      width: PhaseRailLayout.pillWidth + 20,
      height: PhaseRailLayout.heightWithButton + 20,
    );
  }

  Rect? _fieldCardRect(Size viewport, FieldCard fieldCard) {
    final anchoredRect = _fieldAnchors?.slotRects[fieldSlotId(fieldCard)];
    if (anchoredRect != null) {
      return anchoredRect;
    }
    final fallback = fieldCardAnchor(
      viewport,
      fieldCard,
      _board.myController,
      safeRect: DuelRoomLayout.of(context).safeRect,
    );
    return Rect.fromCenter(
      center: fallback,
      width: DuelFieldLayout.slotWidth,
      height: DuelFieldLayout.slotHeight,
    );
  }

  @override
  Widget build(BuildContext context) {
    // 先后攻提示：随 stage 进入 RoomInDuel 触发（isFirstTurn 与 stage 由
    // 服务器在同一帧状态里下发，见 DuelRoomNotifier）。场地页常驻挂载后
    // 不能再靠页面重建兜底；match 模式多局之间 isFirstTurn 可能同值、
    // select 不触发，故改监听 stage 变迁。
    ref.listen(duelRoomProvider.select((s) => s.stage), (prev, next) {
      if (next is! RoomInDuel || prev is RoomInDuel) return;
      final room = ref.read(duelRoomProvider);
      final isFirst = room.isFirstTurn;
      if (isFirst == null || room.selfType == PlayerType.observer) return;
      _revealTurnOrderHint(isFirst);
    });
    ref.listen(duelStatusProvider.select((s) => s.phase), (prev, next) {
      if (!widget.isInDuel || prev == next || next == DuelPhase.idle) return;
      _playBanner(next);
    });

    // 任一子状态变更都触发重建（等价原 ChangeNotifier 全量通知），
    // 读取经上方的 _board/_select/_confirm/_overlay getter。
    // 不再整页 watch 四子状态：各区域经 Consumer + select/派生 provider
    // 订阅自己的切片（HUD/手牌/日志/弹层各自独立重建）。
    if (ref.watch(needsHigherPriorityDismissProvider)) {
      // build 期间不能改状态，推迟到帧末让本地弹层让位。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _overlayN.clearLocalUi();
      });
    }
    return Portal(
      child: Scaffold(
        backgroundColor: DuelTheme.background,
        body: Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            RiverpodAwareGameWidget<DuelFieldGame>(
              key: _gameWidgetKey,
              game: _ensureFlameGame(),
            ),
            // HUD 层仅对局进行中展示；非对局阶段本页作为半透明等待弹窗
            // 背后的场地背景常驻挂载（对齐 godot：duel_ui 决斗开始才显示）。
            if (widget.isInDuel) Positioned.fill(child: _buildHudOverlay()),
          ],
        ),
      ),
    );
  }

  /// 对局 HUD 叠层：顶栏/双方手牌/日志抽屉/选择弹层等全部覆盖件。
  /// 弹层几何与原 build 内联实现一致（统一经 Portal 的 Aligned 锚点避让）。
  Widget _buildHudOverlay() {
    // viewport 仅用于 anchors 缺失时的 fallback 比例估算；
    // 弹层定位与避让统一由 Portal 的 Aligned 锚点负责。
    final viewport = _layout.viewport;
    final hasFieldAnchors = _fieldAnchors != null;
    final phaseRect = _phaseLampRect(viewport);
    // 弹层统一通过 Portal 渲染：底边对齐锚点矩形顶部，
    // 由 flutter_portal 自动避让屏幕边界。
    final overlayAnchor = SafeAligned(
      follower: Alignment.bottomCenter,
      target: Alignment.topCenter,
      offset: const Offset(0, -8),
      safePadding: _layout.safePadding,
    );
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        Consumer(
          builder: (context, ref, _) {
            final show = ref.watch(phaseMenuOpenProvider);
            final entries = ref.watch(phaseActionMenuProvider);
            if (!hasFieldAnchors || !show || entries.isEmpty) {
              return const SizedBox.shrink();
            }
            // 锚定到轨道末端的阶段菜单按钮，菜单在按钮左侧展开
            // （原来锚整条轨道上方：轨道加按钮后高 200+，菜单悬在
            // 屏幕右上方、离点击点远，观感突兀）。
            final buttonRect = _flameGame?.phaseActionButtonRect() ?? phaseRect;
            return Positioned.fromRect(
              rect: buttonRect,
              child: PortalTarget(
                visible: true,
                anchor: SafeAligned(
                  follower: Alignment.centerRight,
                  target: Alignment.centerLeft,
                  offset: const Offset(-8, 0),
                  safePadding: _layout.safePadding,
                ),
                portalFollower: ActionMenu(
                  actions: entries,
                  onDismiss: () =>
                      ref.read(actionMenuProvider.notifier).close(),
                ),
                child: const SizedBox.shrink(),
              ),
            );
          },
        ),
        Consumer(
          builder: (context, ref, _) {
            final card = ref.watch(selectedFieldCardProvider);
            final entries = ref.watch(fieldActionMenuProvider);
            final rect = card == null ? null : _fieldCardRect(viewport, card);
            if (rect == null) return const SizedBox.shrink();
            final menuWidth = menuWidthFor(_layout);
            return Positioned.fromRect(
              rect: rect,
              child: PortalTarget(
                visible: entries.isNotEmpty,
                anchor: overlayAnchor,
                portalFollower: ActionPopover(
                  actions: entries,
                  arrowDx: popoverArrowDx(
                    anchorRect: rect,
                    safeRect: _layout.safeRect,
                    menuWidth: menuWidth,
                  ),
                ),
                child: const SizedBox.shrink(),
              ),
            );
          },
        ),
        // 手牌操作菜单：手牌栏已 Flame 化，菜单仍是 Flutter Portal 弹层，
        // 锚定矩形从游戏侧拉式查询（替代原来的帧末矩形上报）。
        Consumer(
          builder: (context, ref, _) {
            final selectedSeq = ref.watch(selectedHandSequenceProvider);
            final entries = ref.watch(handActionMenuProvider);
            if (selectedSeq == null || entries.isEmpty) {
              return const SizedBox.shrink();
            }
            // 按菜单选中的下标直接查矩形：只开菜单不改 board/select，
            // 游戏侧缓存的 selectedIndex 可能还是上一张卡（菜单会锚到旧卡）。
            final rect = _flameGame?.handCardRect(selectedSeq);
            if (rect == null) return const SizedBox.shrink();
            final menuWidth = menuWidthFor(_layout);
            return Positioned.fromRect(
              rect: rect,
              child: PortalTarget(
                visible: true,
                anchor: overlayAnchor,
                portalFollower: ActionPopover(
                  actions: entries,
                  arrowDx: popoverArrowDx(
                    anchorRect: rect,
                    safeRect: _layout.safeRect,
                    menuWidth: menuWidth,
                  ),
                ),
                child: const SizedBox.shrink(),
              ),
            );
          },
        ),
        Consumer(
          builder: (context, ref, _) {
            final overlayPanels = ref.watch(
              inspectorProvider.select(
                (s) => (
                  hasInspector: s.showInspector,
                  inspectorCode: s.inspectedCardCode,
                  inspectorInfo: s.inspectedCardInfo,
                ),
              ),
            );
            if (overlayPanels.hasInspector) {
              // 卡信息缓存版本号归 board 子状态。
              ref.watch(duelCardInfoProvider.select((s) => s.version));
            }
            return Positioned.fill(
              child: Stack(
                children: [
                  Consumer(
                    builder: (context, ref, _) {
                      final pile = ref.watch(inspectorProvider);
                      final key = pile.multiCardKey;
                      if (key == null) return const SizedBox.shrink();
                      final selectedSeq = pile.selectedMultiCardSequence;
                      return MultiCardInspector(
                        multiCardKey: key,
                        cards: ref.watch(multiCardEntriesProvider(key)),
                        selectedCardSequence: selectedSeq,
                        onCardTap: inspectMultiCardCard,
                        onClose: closeMultiCardInspector,
                        selectedActions: ref.watch(
                          multiCardActionsProvider(key),
                        ),
                        activatableSequences: ref.watch(
                          multiCardActivatableSequencesProvider(key),
                        ),
                        hiddenCount: _boardN.zoneHiddenCount(key),
                        cardNameBuilder: (code) =>
                            _cardInfoN.getCardInfo(code)?.name ?? 'Card #$code',
                      );
                    },
                  ),
                  Consumer(
                    builder: (context, ref, _) {
                      // cardConfirm 子状态、卡名缓存版本与控制者编号在这里
                      // 订阅：确认弹层只吃 props，provider 读取收在页面侧。
                      final panel = ref.watch(
                        cardConfirmProvider.select((s) => s.confirmPanel),
                      );
                      final preview = ref.watch(
                        cardConfirmProvider.select(
                          (s) => (
                            isFloat: s.isFloatPreview,
                            owner: s.floatPreviewOwner,
                            isExtra: s.floatPreviewIsExtra,
                            codes: s.floatPreviewCodes,
                            index: s.floatPreviewIndex,
                          ),
                        ),
                      );
                      // 卡名缓存到达时刷新面板/浮卡文字。
                      ref.watch(duelCardInfoProvider.select((s) => s.version));
                      final myController = ref.watch(
                        duelBoardProvider.select((s) => s.myController),
                      );
                      final confirmN = ref.read(cardConfirmProvider.notifier);
                      final cardInfoN = ref.read(duelCardInfoProvider.notifier);
                      return DuelConfirmDialog(
                        slotRectOf: (key) => _fieldAnchors?.slotRects[key],
                        panel: panel,
                        floatPreviewCodes: preview.codes,
                        floatPreviewOwner: preview.owner,
                        floatPreviewIsExtra: preview.isExtra,
                        floatPreviewIndex: preview.index,
                        isFloatPreview: preview.isFloat,
                        myController: myController,
                        cardNameBuilder: (code) =>
                            cardInfoN.getCardInfo(code)?.name ?? 'Card #$code',
                        onDismiss: confirmN.dismissConfirmPanel,
                        onInspectCard: inspectCard,
                        onInspectPanelCard: inspectPanelCard,
                      );
                    },
                  ),
                  if (overlayPanels.hasInspector)
                    _buildInspector((
                      show: true,
                      code: overlayPanels.inspectorCode,
                      info: overlayPanels.inspectorInfo,
                    )),
                ],
              ),
            );
          },
        ),
        // 非阻塞提醒（错过时点 / 连锁无效 / 引擎提示 / 指示物变化）。
        // 有必答选择窗口时让位，避免盖在弹窗上；与 room3 用同一个
        // [NoticeToast] 组件，提醒数据由战报层（duelLogProvider）写入并定时清空。
        Consumer(
          builder: (context, ref, _) {
            final waiting = ref.watch(
              selectProvider.select((s) => s.isWaitingForInput),
            );
            if (waiting) return const SizedBox.shrink();
            final notice = ref.watch(duelLogProvider.select((s) => s.notice));
            // 居中展示：屏幕正中（而非顶部），有必答弹窗时上方已隐藏。
            return Positioned.fill(
              top: 10 * _layout.uiScale,
              child: Center(
                child: NoticeToast(scale: _layout.uiScale, notice: notice),
              ),
            );
          },
        ),
        // 选择提示弹层：模式判定、呈现与 respondXxx 分发
        // 全部收口在 DuelSelectPrompt。
        if (!_isReplay) DuelSelectPrompt(onInspectCard: inspectCard),
        // 随机判定揭示（抛硬币/掷骰子/随机选中/猜拳结果，只展示不拦截点击）。
        Consumer(
          builder: (context, ref, _) {
            // 揭示层是纯组件：事件/序号/归属在这里订阅后注入。
            final event = ref.watch(randomEventProvider.select((s) => s.event));
            return RandomEventOverlay(
              event: event,
              scale: _layout.uiScale,
              tick: ref.watch(randomEventProvider.select((s) => s.tick)),
              isSelf:
                  event != null &&
                  event.player ==
                      ref.watch(
                        duelBoardProvider.select((b) => b.myController),
                      ),
            );
          },
        ),
        if (_showTurnOrderHint)
          Positioned.fill(
            child: IgnorePointer(
              child: Center(
                child: TurnOrderHint(
                  isFirst: _isFirstTurn,
                  onDismiss: () {
                    if (mounted) {
                      setState(() => _showTurnOrderHint = false);
                    }
                  },
                ),
              ),
            ),
          ),
        if (_bannerPhase != null)
          PhaseBanner(
            key: const ValueKey('duel_phase_banner'),
            phase: _bannerPhase!,
          ),
      ],
    );
  }

  Widget _buildInspector(
    ({bool show, int? code, pkg.CardInfo? info}) inspector,
  ) {
    final inspectedCardCode = inspector.code;
    final inspectedCardInfo = inspectedCardCode == null
        ? inspector.info
        : _cardInfoN.getCardInfo(inspectedCardCode) ?? inspector.info;
    final spec = _layout;
    final rect = cardDetailDrawerRect(spec);
    return Positioned.fromRect(
      rect: rect,
      child: CardDetailInspector(
        code: inspectedCardCode,
        info: inspectedCardInfo,
        onClose: _overlayN.dismissInspector,
        // 抽屉标题/正文随 HUD 局部缩放同步，避免大卡图配小字号。
        style: DuelTheme.cardDetailInspectorStyle.scaled(spec.uiScale),
        maxCardWidth: cardDetailMaxCardWidth(spec),
        closeExtent: (44 * spec.uiScale).clamp(30.0, 44.0),
      ),
    );
  }

  // ---- 交互入口（对照 duel_room2 内联实现） ----

  /// 检视卡片：触发卡信息加载并打开详情抽屉。
  /// 主动加载避免非常规路径（连锁确认等）得知 code 的卡
  /// 一直停留在 Card #xxxx 占位。
  void _inspectCardMut(int? code, {bool preserveMultiCardInspector = false}) {
    if (_isReplay) return;
    if (code == null || code <= 0) return;
    unawaited(_cardInfoN.ensureCardInfo(code));
    _overlayN.applyInspect(
      code,
      _cardInfoN.getCardInfo(code),
      preserveMultiCardInspector: preserveMultiCardInspector,
    );
  }

  void inspectCard(int code) {
    if (_isReplay) return;
    if (code <= 0) return;
    _sound.playDialogOpen();
    _inspectCardMut(code);
  }

  /// 当前是否处于「就地选择」呈现（高亮卡点击即作答）。
  bool get _inlineSelecting =>
      ref.read(selectPromptModeProvider) == SelectPromptMode.inline;

  void inspectPanelCard(int code) {
    if (_isReplay) return;
    if (code <= 0) return;
    _sound.playDialogOpen();
    _inspectCardMut(code, preserveMultiCardInspector: true);
  }
  // ---- 手牌 ----

  /// 手牌单击：选中该手牌并检视（清掉浏览器/场上选中与阶段菜单）。
  void handleHandCardTap(int sequence, int code) {
    if (_isReplay || code <= 0) return;
    if (!_canAct) {
      _inspectCardMut(code);
      return;
    }
    // HUD 隐藏（猜拳/等待阶段场地页仅作背景）时不响应手牌点击：
    // HandFanComponent 靠 renderTree 早退隐藏，但 Flame 点击分发不
    // 随渲染关闭，隐形卡仍可被点中。
    if (!widget.isInDuel) return;
    // 就地选择窗口优先：高亮卡点击即选择/连锁，其余卡仅检视。
    if (_inlineSelecting) {
      /// 就地选择模式下点击手牌：作答交给 [SelectNotifier.respondInlineTap]，
      /// 未命中候选项时仅检视卡片并保留手牌选择态。
      _selectN.respondSelect(
        zoneKeyOf(_board.myController, CARD_ZONE_HAND, sequence),
      );
      // 手牌选中已归操作菜单层，「保留选中」这个参数不复存在：
      // 命中与未命中都照常检视（与 room3 一致）。
      _inspectCardMut(code);
      return;
    }
    _showHandCardMenu(sequence, code);
  }

  /// 右键/辅助点击手牌：始终打开检视与手牌动作菜单，
  /// 不受就地选择窗口影响。
  void handleHandCardSecondaryTap(int sequence, int code) {
    if (_isReplay || code <= 0) return;
    if (!_canAct) {
      _inspectCardMut(code);
      return;
    }
    if (!widget.isInDuel) return;
    _sound.playDialogOpen();
    _showHandCardMenu(sequence, code);
  }

  void _showHandCardMenu(int sequence, int code) {
    unawaited(_cardInfoN.ensureCardInfo(code));
    ref.read(actionMenuProvider.notifier).openHand(sequence);
    _overlayN.applyInspect(code, _cardInfoN.getCardInfo(code));
  }

  void handleFieldCardTap(FieldCard? fieldCard, int? code) {
    if (_isReplay) return;
    if (!_canAct) {
      _inspectCardMut(code ?? fieldCard?.code);
      return;
    }
    // 与 handleHandCardTap 同理：HUD 隐藏阶段不响应场上点击。
    if (!widget.isInDuel) return;
    // 就地选择窗口优先：高亮卡点击即选择/连锁，其余卡仅检视。
    if (fieldCard != null && _inlineSelecting) {
      /// 就地选择模式下点击场上卡：作答交给 [SelectNotifier.respondInlineTap]，
      /// 未命中候选项时仍检视卡片。
      _selectN.respondSelect(fieldCard.zoneKey);
      _inspectCardMut(fieldCard.code);
      return;
    }
    _showFieldCardMenu(fieldCard, code);
  }

  /// 右键/辅助点击场上卡：始终打开检视与动作菜单，
  /// 不受就地选择窗口影响。
  void handleFieldCardSecondaryTap(FieldCard fieldCard, int code) {
    if (_isReplay) return;
    if (!_canAct) {
      _inspectCardMut(code);
      return;
    }
    if (!widget.isInDuel) return;
    _sound.playDialogOpen();
    _showFieldCardMenu(fieldCard, code);
  }

  void _showFieldCardMenu(FieldCard? fieldCard, int? code) {
    final effectiveCode = code ?? fieldCard?.code;
    if (effectiveCode != null) {
      _inspectCardMut(effectiveCode);
    }
    // 菜单派生只依赖 board（场地卡与我的控制者编号），read 对应子状态。
    final actions = fieldCard == null
        ? const <PlaymatResolvedAction>[]
        : resolveFieldActions(fieldCard, _select, ref.read(duelBoardProvider));
    if (fieldCard == null || actions.isEmpty) {
      ref.read(actionMenuProvider.notifier).close();
    } else {
      ref.read(actionMenuProvider.notifier).openField(fieldCard);
    }
  }

  static bool isBrowsableZone(String zoneKey) {
    switch (zoneKey) {
      case 'self_grave':
      case 'opp_grave':
      case 'self_removed':
      case 'opp_removed':
      case 'self_extra':
      case 'opp_extra':
        return true;
      default:
        return false;
    }
  }

  void handleZoneInspect(String zoneKey) {
    if (_isReplay) return;
    if (isBrowsableZone(zoneKey)) {
      openMultiCardInspector(zoneKey);
    }
  }

  void openMultiCardInspector(String zoneKey) {
    if (_isReplay) return;
    _sound.playZoneOpen();
    _overlayN.openMultiCardInspector(zoneKey);
  }

  void closeMultiCardInspector() {
    if (!_overlayN.closeMultiCardInspector()) return;
    _sound.playZoneClose();
  }

  void inspectMultiCardCard(int sequence, int code) {
    if (_isReplay) return;
    unawaited(_cardInfoN.ensureCardInfo(code));
    _overlayN.applyMultiCardCardInspect(
      sequence,
      code,
      _cardInfoN.getCardInfo(code),
    );
  }

  void togglePhaseMenu() {
    if (!_canAct) return;
    if (ref.read(phaseActionsProvider).isEmpty) {
      return;
    }
    final next = !ref.read(phaseMenuOpenProvider);
    if (next) {
      _sound.playMenuOpen();
    } else {
      _sound.playMenuClose();
    }
    next
        ? ref.read(actionMenuProvider.notifier).openPhase()
        : ref.read(actionMenuProvider.notifier).close();
  }
}

/// 按 [DuelRoomLayoutSpec] 推算棋盘右缘与回合轨道屏幕矩形，口径与
/// `DuelFieldGame.applyImmersiveCamera` + `DuelFieldAnchorMixin.buildAnchorDataForSize`
/// 一致：横屏挖孔按左右对称、上下并入 HUD 预留带；`columnStretch` 只拉伸列距。
({double boardRight, Rect railRect}) fieldHudAnchorForLayout(
  DuelRoomLayoutSpec layout,
) {
  final safe = layout.safeRect;
  final stage = layout.stageRect;
  if (safe.isEmpty || stage.isEmpty) {
    return (boardRight: 0, railRect: Rect.zero);
  }
  final side = math.max(layout.safePadding.left, layout.safePadding.right);
  final insets = stage.top - safe.top;
  final columnExtension = DuelFieldLayout.lastColX * (layout.columnStretch - 1);
  final contentWidth = PhaseRailLayout.boardContentWidth + 2 * columnExtension;
  final cameraLayout = CameraViewportLayout.resolve(
    layout.viewport,
    safePadding: layout.safePadding.copyWith(left: side, right: side),
    hudInsets: EdgeInsets.fromLTRB(
      PlayerStatusLayout.horizontalReserve(
        safe,
        contentWidth,
        scale: layout.statusScale,
      ),
      insets,
      0,
      insets,
    ),
  );
  final fit = CameraViewportFit.resolve(
    layout: cameraLayout,
    contentSize: Size(contentWidth, 510),
    minZoom: 0.1,
    maxZoom: math.max(2.6, 2.6 * layout.scale),
  );
  final zoom = fit.zoom;
  final center =
      Offset(layout.viewport.width / 2, layout.viewport.height / 2) +
      fit.worldCenter * zoom;
  final boardRight =
      center.dx + (DuelFieldLayout.boardHalfWidth + columnExtension) * zoom;
  final railCenter = Offset(
    center.dx + (PhaseRailLayout.centerX + columnExtension) * zoom,
    center.dy +
        (PhaseRailLayout.centerY + PhaseRailLayout.actionButtonShift) * zoom,
  );
  final railRect = Rect.fromCenter(
    center: railCenter,
    width: (PhaseRailLayout.turnBadgeWidth + 20) * zoom,
    height: (PhaseRailLayout.heightWithSurrenderBadgeAndButton + 20) * zoom,
  );
  return (boardRight: boardRight, railRect: railRect);
}

/// 连锁工具贴我方 LP 上沿，右侧贴额外卡组左沿。
Offset fieldChainToolAnchor(
  DuelRoomLayoutSpec layout,
  double boardRight,
  Rect rail,
) {
  final zoom =
      rail.height / (PhaseRailLayout.heightWithSurrenderBadgeAndButton + 20);
  final extension = DuelFieldLayout.lastColX * (layout.columnStretch - 1);
  final centerX =
      boardRight - (DuelFieldLayout.boardHalfWidth + extension) * zoom;
  final centerY =
      rail.center.dy -
      (PhaseRailLayout.centerY + PhaseRailLayout.actionButtonShift) * zoom;
  final edge = Offset(
    centerX +
        (-252 * layout.columnStretch - DuelFieldLayout.slotWidth / 2) * zoom,
    centerY + DuelFieldLayout.boardRect.bottom * zoom,
  );
  final lp = PlayerStatusLayout.screenRect(
    isSelf: true,
    safeRect: layout.safeRect,
    extraEdge: edge,
    scale: layout.statusScale,
    gap: 8 * layout.scale,
  );
  return Offset(edge.dx - 6 * layout.toolbarScale, lp.top);
}
