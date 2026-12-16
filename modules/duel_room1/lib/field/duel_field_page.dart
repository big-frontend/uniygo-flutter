import 'dart:async';

import 'package:biz/service_providers.dart';
import 'package:biz/ygo_sound_service.dart';
import 'package:biz/duel/states/playmat_anchor_data.dart';
import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/duel/field/card_confirm_provider.dart';
import 'package:biz/duel/states/card_confirm_state.dart';
import 'package:biz/duel/field/duel_card_info_provider.dart';
import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/duel/states/duel_board_state.dart';
import 'package:biz/duel/field/duel_chain_provider.dart';
import 'package:biz/duel/states/duel_chain_state.dart';
import 'package:biz/util/action_resolve.dart';
import 'package:biz/duel/field/action_menu_provider.dart';
import 'package:biz/duel/field/inspector_provider.dart';
// 只为 teamDisplayName / teamOfSeat 等顶层纯函数（DuelFieldState 本身
// 已不再是 provider，页面不再读整份快照）。
import 'package:biz/duel/states/duel_field_helpers.dart';
import 'package:biz/duel/field/duel_status_provider.dart';
import 'package:biz/duel/field/duel_shuffle_provider.dart';
import 'package:biz/duel/states/duel_shuffle_state.dart';
import 'package:biz/duel/field/duel_lp_provider.dart';
import 'package:biz/duel/states/duel_status_state.dart';
import 'package:biz/duel/field/inspector_provider.dart';
import 'package:biz/duel/states/inspector_state.dart';
import 'package:biz/duel/field/random_event_provider.dart';
import 'package:biz/duel/field/select_provider.dart';
import 'package:biz/widgets/random_event_overlay.dart';
import 'package:biz/duel/states/field_card.dart';
import 'package:biz/util/field_zone_key.dart';
import 'package:duelink/duelink.dart';
import 'package:biz/duel/states/playmat_resolved_action.dart';
import 'package:duel_room1/field/widgets/confirm/duel_confirm_dialog.dart';
import 'package:duel_room1/field/duel_select_prompt.dart';
import 'package:duelink/duelink.dart' show PlayerInfo, PlayerType, RoomInDuel;
import 'package:flame/game.dart';
import 'package:resource_data/card_info.dart' as pkg;
import 'package:flutter/material.dart';
import 'package:flutter_portal/flutter_portal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:duel_room1/field/duel_field_game.dart';
import 'package:duel_room1/field/util/chain_order_map.dart';
import 'package:duel_room1/field/models/flame_field_snapshot.dart';
import 'package:duel_room1/field/components/phase_rail/phase_rail_layout.dart';
import 'package:duel_room1/field/widgets/inspector/card_detail_drawer.dart';
import 'package:duel_room1/field/widgets/inspector/multi_card_inspector.dart';
import 'package:duel_room1/field/widgets/menus/duel_field_popover_layout.dart';
import 'package:duel_room1/field/widgets/menus/action_menu.dart';
import 'package:duel_room1/field/widgets/menus/action_popover.dart';
import 'package:duel_room1/field/widgets/menus/phase_action_menu.dart';
import 'package:duel_room1/field/widgets/turn_order_hint.dart';
import 'package:duel_room1/platform/platform_adaptive.dart';
import 'package:duel_room1/duel_room_exit.dart';
import 'package:duel_room1/layout/duel_room_layout.dart';

import 'components/hand_fan/hand.dart';
import 'package:biz/duel/states/select/select_prompt.dart';
import 'package:biz/duel/states/select_state.dart';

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
///   widget 层经 listenManual 订阅 duelField/selectWindow 后把
///   [FlameFieldSnapshot] 推入 [DuelFieldGame]（不走 build 副作用），
///   Flame component 不直接 watch，渲染循环与 Riverpod 解耦；
///   Flame 侧槽位组件布局期一次建好，快照变化只原地更新内容。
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

  const DuelFieldPage(this.players, {super.key, this.isInDuel = true});

  @override
  ConsumerState<DuelFieldPage> createState() => _DuelFieldPageState();
}

class _DuelFieldPageState extends ConsumerState<DuelFieldPage> {
  DuelRoomLayoutSpec? _layoutSpec;

  DuelRoomLayoutSpec get _layout => _layoutSpec ?? DuelRoomLayout.of(context);

  DuelFieldGame? _flameGame;
  PlaymatAnchorData? _fieldAnchors;

  /// 双方各自的洗牌 tick（单调递增）：handShuffleTick 是全局共享序号，
  /// 直接透传给两侧手牌栏会在"对方洗牌→己方洗牌"时把 0 值变化误判成
  /// 新的洗牌事件，这里按 player 拆成每侧独立的单调 tick。
  int _selfHandShuffleTick = 0;
  int _oppHandShuffleTick = 0;

  // 快照推送订阅：只有场地/选择窗口状态变化才推入 Flame，
  // 替代原先 build 路径上的 applySnapshot 副作用。
  // 战场状态拆成四个子 provider 后，快照组装要一起读四份，所以四个
  // 子 provider 各订阅一次、共用同一个推快照回调。
  final List<ProviderSubscription<Object?>> _fieldSubs = [];
  ProviderSubscription<SelectState>? _selectSub;
  ProviderSubscription<CardConfirmState>? _confirmSub;
  ProviderSubscription<InspectorState>? _overlaySub;

  // 先后攻提示：进入场地页时居中短暂展示一次。
  bool _showTurnOrderHint = false;
  bool _isFirstTurn = false;

  // 战场四个子状态 + 跨状态控制器的便捷访问；读取经 ref.read，
  // 重建由 build 里的 ref.watch / initState 的订阅驱动。
  //
  // 拆分后不再有单体 DuelFieldState：读哪个字段就取哪个子状态
  // （board=场地事实 / hud=LP·阶段·计时 / effect=表现事件 / chain=连锁）。
  DuelBoardState get _board => ref.read(duelBoardProvider);

  DuelStatusState get _status => ref.read(duelStatusProvider);

  DuelLpState get _lp => ref.read(duelLpProvider);

  DuelShuffleState get _shuffle => ref.read(duelShuffleProvider);

  DuelChainState get _chain => ref.read(duelChainProvider);

  SelectState get _select => ref.read(selectProvider);

  InspectorState get _overlay => ref.read(inspectorProvider);

  CardConfirmState get _confirm => ref.read(cardConfirmProvider);

  /// 卡信息缓存（getCardInfo / ensureCardInfo）与战报归 board 子 notifier。
  DuelBoardNotifier get _boardN => ref.read(duelBoardProvider.notifier);

  /// 卡信息加载/缓存另立 provider。
  DuelCardInfoNotifier get _cardInfoN =>
      ref.read(duelCardInfoProvider.notifier);

  SelectNotifier get _selectN => ref.read(selectProvider.notifier);

  InspectorNotifier get _overlayN => ref.read(inspectorProvider.notifier);

  YgoSoundService get _sound => ref.read(ygoSoundServiceProvider);

  @override
  void initState() {
    super.initState();
    _scheduleTurnOrderHint();
    // 快照组装要 board+hud+effect+chain 的全部字段：四个子 provider 各
    // 订阅一次，任一子状态变化都推一次快照（等价原单体状态的整份通知）。
    _fieldSubs.addAll([
      ref.listenManual(duelBoardProvider, (_, _) => _pushSnapshot()),
      ref.listenManual(duelStatusProvider, (_, _) => _pushSnapshot()),
      ref.listenManual(duelLpProvider, (_, _) => _pushSnapshot()),
      ref.listenManual(duelShuffleProvider, (_, _) => _pushSnapshot()),
      ref.listenManual(duelChainProvider, (_, _) => _pushSnapshot()),
    ]);
    _selectSub = ref.listenManual(selectProvider, (_, _) => _pushSnapshot());
    // 手牌已 Flame 化：选中/高亮/确认等交互态也在快照里，
    // 这两个 provider 的变化同样要推快照。
    _confirmSub = ref.listenManual(
      cardConfirmProvider,
      (_, _) => _pushSnapshot(),
    );
    _overlaySub = ref.listenManual(
      inspectorProvider,
      (_, _) => _pushSnapshot(),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final spec = DuelRoomLayout.of(context);
    if (_layoutSpec == spec) return;
    _layoutSpec = spec;
    _flameGame?.setLayoutSpec(spec);
  }

  @override
  void dispose() {
    for (final sub in _fieldSubs) {
      sub.close();
    }
    _fieldSubs.clear();
    _selectSub?.close();
    _confirmSub?.close();
    _overlaySub?.close();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant DuelFieldPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isInDuel == widget.isInDuel) return;
    // 手牌栏可见性跟随 HUD（猜拳/等待阶段场地页仅作背景）。
    _flameGame?.setHandBarsVisible(widget.isInDuel);
    // HUD 由隐藏转为可见（如猜拳结果最短停留结束进入对局）时，
    // 补播停留期间排队但未能播放的抽卡/发牌动画（双方各自补播）。
    if (widget.isInDuel) {
      _flameGame?.resumePendingDrawFlights();
    }
  }

  /// 把最新快照推入 Flame 游戏（订阅回调与首帧初始化共用）。
  /// world 未加载完成时 applySnapshot 只替换快照引用，安全。
  void _pushSnapshot() {
    _flameGame?.applySnapshot(_buildFlameSnapshot());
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
      _status.currentPlayer == _board.myController &&
      ref.read(phaseActionsProvider).isNotEmpty;

  /// 投降按钮（阶段轨道顶端）可用性：对局进行中且非观战。
  /// 用 ref.read：会被 Flame 侧 isSurrenderEnabled 回调在 build 外调用。
  bool _canSurrender() =>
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
      onCardSelect: handleFieldCardTap,
      onZoneInspect: handleZoneInspect,
      onPhaseLampTap: togglePhaseMenu,
      isPhaseLampEnabled: _canTapPhaseLamp,
      onSurrenderTap: _handleSurrenderTap,
      isSurrenderEnabled: _canSurrender,
      onPlaceSlotTap: _selectN.respondSelectPlaceKey,
      onHandCardTap: handleHandCardTap,
      onHandCardSecondaryTap: handleHandCardSecondaryTap,
      onFieldCardSecondaryTap: handleFieldCardSecondaryTap,
      contextMenuEnabled: PlatformAdaptive.of(context).supportsContextMenu,
      onAnchorsChanged: _handleAnchorsChanged,
    );
    _flameGame = game;
    // 手牌栏可见性随页面状态初始化（后续变化由 didUpdateWidget 推送）。
    game.setFieldVisible(widget.isInDuel);
    game.setHandBarsVisible(widget.isInDuel);
    game.setLayoutSpec(_layout);
    // 初始快照推迟到首帧后推入（此时 Provider 已可读；
    // 后续变化由 listenManual 订阅驱动，不走 build）。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _pushSnapshot();
    });
    return game;
  }

  void _handleAnchorsChanged(PlaymatAnchorData anchors) {
    if (!mounted || _fieldAnchors?.signature == anchors.signature) {
      return;
    }
    _fieldAnchors = anchors;
    // Defer setState to post-frame: onGameResize may fire during Flame's
    // LayoutBuilder build, and calling setState during build is forbidden.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  // ---- 视图数据与锚点 ----

  /// 从 biz/duel 的四个子 provider 组装推入 Flame 的状态快照。
  ///
  /// 快照必须是一份自洽的整份视图：先各自 read 一次四个子状态，再从这些
  /// 局部快照里取字段（同一次组装内不会读到跨子状态的新旧混合）。
  FlameFieldSnapshot _buildFlameSnapshot() {
    final board = _board;
    final hud = _status;
    final lp = _lp;
    final shuffle = _shuffle;
    final chain = _chain;
    return FlameFieldSnapshot(
      fieldCards: Map<String, FieldCard>.from(board.fieldCards),
      myController: board.myController,
      phase: hud.phase,
      inDamageStep: lp.inDamageStep,
      battlePresentation: board.battlePresentation,
      selfDeckShuffleTick: shuffle.selfDeckShuffleTick,
      oppDeckShuffleTick: shuffle.oppDeckShuffleTick,
      selfExtraShuffleTick: shuffle.selfExtraShuffleTick,
      oppExtraShuffleTick: shuffle.oppExtraShuffleTick,
      summonEffectTick: board.summonEffectTick,
      summonEffectEvent: board.summonEffectEvent,
      cardMoveTick: board.cardMoveTick,
      cardMoveEvent: board.cardMoveEvent,
      selfDeck: board.selfDeck,
      oppDeck: board.oppDeck,
      zoneCodes: {
        for (final key in const [
          'self_grave',
          'opp_grave',
          'self_extra',
          'opp_extra',
          'self_removed',
          'opp_removed',
        ])
          key: board.getZoneCodes(key),
      },
      inlineSelectedFieldKeys: ref.read(inlineSelectedFieldKeysProvider),
      inlineSelectableFieldKeys: ref.read(inlineSelectableFieldKeysProvider),
      placeTargetFieldKeys: ref.read(placeTargetFieldKeysProvider),
      activatableZoneKeys: ref.read(activatableZoneKeysProvider),
      chainOrderBySlotKey: buildChainOrderMaps(
        chain.chains,
        board.myController,
      ).field,
      selfHand: _buildSelfHandSnapshot(),
      oppHand: _buildOppHandSnapshot(),
      // ── HUD 字段（回合徽章/中央计时/左侧状态卡；不参与快照判等）──
      turnCount: hud.turnCount,
      currentPlayer: hud.currentPlayer,
      selfTimeLeft: hud.selfTimeLeft,
      opponentTimeLeft: hud.opponentTimeLeft,
      selfLp: lp.selfLp,
      opponentLp: lp.opponentLp,
      selfExtra: board.selfExtra,
      oppExtra: board.oppExtra,
      selfGrave: board.selfGrave,
      oppGrave: board.oppGrave,
      selfRemoved: board.selfRemoved,
      oppRemoved: board.oppRemoved,
      selfName: _selfName,
      oppName: _oppName,
      lpChangeTick: lp.lpChangeTick,
      lpChangeEvent: lp.lpChangeEvent,
    );
  }

  /// 我方显示名：players 取局中最新（status 子状态的 players），
  /// 未下发时退回 widget.players；tag 模式同队名字 " / " 连接。
  // 引擎编号 → 座位映射的玩家列表取 status 子状态（与旧的聚合口径一致）。
  String get _selfName => teamDisplayName(
    _board.teamOfEnginePlayer(_board.myController, _status.players),
    _effectivePlayers,
    fallback: '我方',
  );

  String get _oppName => teamDisplayName(
    _board.teamOfEnginePlayer(1 - _board.myController, _status.players),
    _effectivePlayers,
    fallback: '对方',
  );

  List<PlayerInfo> get _effectivePlayers =>
      _status.players.isNotEmpty ? _status.players : widget.players;

  /// 己方手牌快照（底部手牌栏）。
  ///
  /// 高亮/勾选集合的来源与原 Flutter 版 HandCardsBar 挂载处一致：
  /// 手牌确认（MSG_CONFIRM_CARDS）优先，否则就地选择窗口的高亮/勾选。
  HandSnapshot _buildSelfHandSnapshot() {
    final confirm = _confirm;
    final isDuelist = ref.read(duelRoomProvider).selfType.isDuelist;
    final inlineActive =
        ref.read(selectPromptModeProvider) == SelectPromptMode.inline;
    final confirmedOnSelf =
        confirm.confirmedHandOwner == _board.myController &&
        confirm.confirmedHandSequences.isNotEmpty;
    return HandSnapshot(
      codes: _board.selfHand,
      // 观战者（非决斗位）不显示卡面：selfHand 的 0 占位码会渲染成卡背。
      faceUp: isDuelist,
      selectedIndex: ref.read(selectedHandSequenceProvider),
      highlightedIndices: confirmedOnSelf
          ? confirm.confirmedHandSequences
          : inlineActive
          ? ref.read(inlineSelectableHandSequencesProvider)
          : const {},
      checkedIndices: inlineActive
          ? ref.read(inlineSelectedHandSequencesProvider)
          : const {},
      chainOrderByIndex: buildChainOrderMaps(
        _chain.chains,
        _board.myController,
      ).selfHand,
      shuffleTick: _selfHandShuffleTick,
    );
  }

  /// 对方手牌快照（顶部手牌栏；卡面恒为卡背）。
  HandSnapshot _buildOppHandSnapshot() {
    final confirm = _confirm;
    final confirmedOnOpp =
        confirm.confirmedHandOwner != _board.myController &&
        confirm.confirmedHandSequences.isNotEmpty;
    return HandSnapshot(
      codes: _board.opponentHand,
      faceUp: false,
      selectedIndex: null,
      highlightedIndices: confirmedOnOpp
          ? confirm.confirmedHandSequences
          : const {},
      checkedIndices: const {},
      chainOrderByIndex: buildChainOrderMaps(
        _chain.chains,
        _board.myController,
      ).oppHand,
      shuffleTick: _oppHandShuffleTick,
    );
  }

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
    // 抽卡事件（MSG_DRAW）：FIFO 队列播放 Flame 飞行动画。
    // 动画事件归 board 子状态，单字段订阅到该子 provider 即可。
    ref.listen(duelBoardProvider.select((s) => s.drawAnimationEvent), (
      prev,
      next,
    ) {
      final game = _flameGame;
      if (game == null) return;
      if (next == null) {
        game.clearDrawQueue();
        return;
      }
      game.submitDrawEvent(next);
    });
    // 洗手牌事件（MSG_SHUFFLE_HAND）：按 player 拆到每侧独立的单调 tick。
    // 洗切计数/触发方与洗切状态都在 duelShuffleProvider。
    ref.listen(duelShuffleProvider.select((s) => s.handShuffleCount), (
      prev,
      next,
    ) {
      if (next == 0) return;
      final shufflePlayer = ref.read(duelShuffleProvider).handShufflePlayer;
      final myController = ref.read(duelBoardProvider).myController;
      setState(() {
        if (shufflePlayer == myController) {
          _selfHandShuffleTick = next;
        } else {
          _oppHandShuffleTick = next;
        }
      });
      // tick 随快照进 Flame：本监听（build 注册）晚于 initState 注册的
      // 快照订阅，boardSub 推送的仍是旧 tick，这里更新后补推一次。
      _pushSnapshot();
    });
    return Portal(
      child: Scaffold(
        backgroundColor: const Color(0xFF010308),
        body: Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            GameWidget(game: _ensureFlameGame()),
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
                portalFollower: PhaseActionMenu(actions: entries),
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
            final rect = _flameGame?.selectedHandCardRect();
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
        // 选择提示弹层：模式判定、呈现与 respondXxx 分发
        // 全部收口在 DuelSelectPrompt。
        DuelSelectPrompt(onInspectCard: inspectCard),
        // 随机判定揭示（抛硬币/掷骰子/随机选中/猜拳结果，只展示不拦截点击）。
        Consumer(
          builder: (context, ref, _) {
            // 揭示层是纯组件：事件/序号/归属在这里订阅后注入。
            final event = ref.watch(randomEventProvider.select((s) => s.event));
            return RandomEventOverlay(
              event: event,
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
      child: CardDetailDrawer(
        cardInfo: inspectedCardInfo,
        cardCode: inspectedCardCode,
        onClose: _overlayN.dismissInspector,
      ),
    );
  }

  // ---- 交互入口（对照 duel_room2 内联实现） ----

  /// 检视卡片：触发卡信息加载并打开详情抽屉。
  /// 主动加载避免非常规路径（连锁确认等）得知 code 的卡
  /// 一直停留在 Card #xxxx 占位。
  void _inspectCardMut(int? code, {bool preserveMultiCardInspector = false}) {
    if (code == null || code <= 0) return;
    unawaited(_cardInfoN.ensureCardInfo(code));
    _overlayN.applyInspect(
      code,
      _cardInfoN.getCardInfo(code),
      preserveMultiCardInspector: preserveMultiCardInspector,
    );
  }

  void inspectCard(int code) {
    if (code <= 0) return;
    _sound.playDialogOpen();
    _inspectCardMut(code);
  }

  /// 当前是否处于「就地选择」呈现（高亮卡点击即作答）。
  bool get _inlineSelecting =>
      ref.read(selectPromptModeProvider) == SelectPromptMode.inline;

  void inspectPanelCard(int code) {
    if (code <= 0) return;
    _sound.playDialogOpen();
    _inspectCardMut(code, preserveMultiCardInspector: true);
  }
  // ---- 手牌 ----

  /// 手牌单击：选中该手牌并检视（清掉浏览器/场上选中与阶段菜单）。
  void handleHandCardTap(int sequence, int code) {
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
    if (isBrowsableZone(zoneKey)) {
      openMultiCardInspector(zoneKey);
    }
  }

  void openMultiCardInspector(String zoneKey) {
    _sound.playZoneOpen();
    _overlayN.openMultiCardInspector(zoneKey);
  }

  void closeMultiCardInspector() {
    if (!_overlayN.closeMultiCardInspector()) return;
    _sound.playZoneClose();
  }

  void inspectMultiCardCard(int sequence, int code) {
    unawaited(_cardInfoN.ensureCardInfo(code));
    _overlayN.applyMultiCardCardInspect(
      sequence,
      code,
      _cardInfoN.getCardInfo(code),
    );
  }

  void togglePhaseMenu() {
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
