import 'dart:async' show scheduleMicrotask;
import 'dart:ui' as ui;

import 'util/duel_field_layout.dart';

import 'package:biz/card_image_loader.dart';
import 'package:biz/duel/field/action_menu_provider.dart';
import 'package:biz/duel/field/card_confirm_provider.dart';
import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/util/chain_departure_stage.dart';
import 'package:biz/duel/field/duel_chain_provider.dart';
import 'package:biz/duel/field/duel_lp_provider.dart';
import 'package:biz/duel/field/duel_shuffle_provider.dart';
import 'package:biz/duel/field/duel_status_provider.dart';
import 'package:biz/duel/field/select_provider.dart';
import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/duel/states/card_confirm_state.dart';
import 'package:biz/duel/states/duel_board_state.dart';
import 'package:biz/duel/states/duel_chain_state.dart';
import 'package:biz/duel/states/duel_field_helpers.dart';
import 'package:biz/duel/states/duel_shuffle_state.dart';
import 'package:biz/duel/states/duel_status_state.dart';
import 'package:biz/duel/states/select_state.dart';
import 'package:biz/duel/states/field_card.dart';
import 'package:duelink/duelink.dart' show PlayerInfo;
import 'package:flame_riverpod/flame_riverpod.dart';
import 'package:flutter/foundation.dart' show listEquals, mapEquals, setEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:biz/duel/states/playmat_anchor_data.dart';
import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import 'components/player_status/player_status_layout.dart';
import 'util/chain_order_map.dart';
import 'util/camera_viewport_layout.dart';
import 'game/duel_field_anchor_mixin.dart';
import 'game/duel_field_camera_mixin.dart';
import 'game/duel_field_effect_mixin.dart';
import 'package:biz/duel/field/duel_attack_provider.dart';
import 'package:biz/duel/states/duel_attack_state.dart';

import 'game/duel_field_query_mixin.dart';
import 'game/field_scene_mixin.dart';
import 'package:duel_room1/field/components/phase_rail/phase_rail_layout.dart';
import 'package:duel_room1/duel_room_layout.dart';

export 'util/duel_field_layout.dart';

part 'game/field_preview_mixin.dart';

/// 决斗场地 FlameGame：相机、世界组件、直接消费的 Provider 状态与 Flutter 锚点。
class DuelFieldGame extends FlameGame
    with
        RiverpodGameMixin,
        ScaleDetector,
        ScrollDetector,
        DuelFieldCameraMixin,
        FieldSceneMixin,
        DuelFieldQueryMixin,
        DuelFieldEffectMixin,
        DuelFieldAnchorMixin {
  static const double _boardContentHeight = 510.0;

  @override
  double get boardContentWidth =>
      PhaseRailLayout.boardContentWidth + 2 * columnExtension;
  @override
  double get columnStretch => activeLayout.columnStretch;
  @override
  double get columnExtension => DuelFieldLayout.lastColX * (columnStretch - 1);

  @override
  double get boardContentHeight => _boardContentHeight;

  @override
  double get horizontalReserved => PlayerStatusLayout.horizontalReserve(
    safeRect,
    boardContentWidth,
    scale: activeLayout.statusScale,
  );

  DuelRoomLayoutSpec? _layoutSpec;

  /// 当前生效布局规格：页面注入的规格在窗口尺寸一致时直接复用；
  /// 尺寸尚未同步（改窗第一帧）或独立挂载（测试/预览）时按实际视口即时推导。
  @override
  DuelRoomLayoutSpec get activeLayout {
    final spec = _layoutSpec;
    final current = Size(size.x, size.y);
    if (spec != null && spec.viewport == current) return spec;
    return DuelRoomLayoutSpec.resolve(
      current,
      spec?.safePadding ?? EdgeInsets.zero,
    );
  }

  @override
  EdgeInsets get viewPadding => _layoutSpec?.safePadding ?? EdgeInsets.zero;

  @override
  Rect get safeRect => CameraViewportLayout.resolve(
    Size(size.x, size.y),
    safePadding: viewPadding,
  ).safeRect;

  @override
  void Function(FieldCard? card, int? code)? onCardSelect;
  @override
  void Function(String zoneKey)? onZoneInspect;
  @override
  void Function(int)? onPhaseTap;
  @override
  bool Function(int)? isPhaseEnabled;
  @override
  VoidCallback? onSurrenderTap;
  @override
  bool Function()? isSurrenderEnabled;
  @override
  void Function(String slotKey)? onPlaceSlotTap;
  @override
  void Function(int index, int code)? onHandCardTap;
  @override
  void Function(int index, int code)? onHandCardSecondaryTap;

  /// 长按手牌回调（触屏端按住预览大图）。
  @override
  void Function(int index, int code)? onHandCardLongPress;
  void Function(FieldCard card, int code)? onFieldCardSecondaryTap;
  @override
  final bool contextMenuEnabled;

  /// 页面兜底玩家列表（status 子状态未下发时用于解析显示名）。
  List<PlayerInfo> players;

  /// 是否订阅 Provider；关闭时由外部直接注入状态（预览/测试）。
  final bool listenProviders;

  final List<ProviderSubscription<Object?>> _providerSubs = [];
  bool _providerSubsAttached = false;
  int _selfHandShuffleTick = 0;
  int _oppHandShuffleTick = 0;

  // ── 当前对局状态（provider 订阅刷新；listenProviders=false 时可由外部注入）──
  @override
  DuelBoardState boardState = const DuelBoardState();
  @override
  DuelAttackState attackState = const DuelAttackState();
  @override
  DuelStatusState statusState = const DuelStatusState();
  @override
  DuelLpState lpState = const DuelLpState();
  @override
  DuelShuffleState shuffleState = const DuelShuffleState();
  DuelChainState chainState = const DuelChainState();
  @override
  CardConfirmState confirmState = const CardConfirmState();
  bool _selfIsDuelist = false;
  SelectPromptMode _selectPromptMode = SelectPromptMode.none;
  int? _selectedHandSequence;
  Set<int> _inlineSelectableHandSequences = const {};
  Set<int> _inlineSelectedHandSequences = const {};
  Set<String> _inlineSelectedFieldKeys = const {};
  Set<String> _inlineSelectableFieldKeys = const {};
  Set<String> _placeTargetFieldKeys = const {};
  Set<String> _activatableZoneKeys = const {};
  ChainOrderMaps _chainOrders = (
    field: const {},
    selfHand: const {},
    oppHand: const {},
  );
  ChainFailureMaps _chainFailureMaps = (
    field: const {},
    selfHand: const {},
    oppHand: const {},
  );

  /// 连锁演出暂存：发动代价的卡先留在原地，等失败/结算落定再放行。
  final ChainDepartureStage _departureStage = ChainDepartureStage();

  @override
  ValueChanged<PlaymatAnchorData>? onAnchorsChanged;

  /// 上次已消费的 LP 变动 tick（归零视为新对局并清空 toast）。
  int _lastLpChangeTick = 0;

  DuelFieldGame({
    this.players = const [],
    this.listenProviders = true,
    this.contextMenuEnabled = false,
  });

  @override
  Color backgroundColor() => Colors.transparent;

  // ───────────────────────── Component 生命周期 ─────────────────────────

  /// 组件一次性加载完成时由 Flame 异步调用（先于 [onMount]）。
  ///
  /// 装配 2D 场景组件树；订阅模式下注册全部 Riverpod Provider 监听，
  /// 并在首帧后拉取一次当前状态刷新场景。必须在开始时 `await super.onLoad()`
  /// 以保留 [FlameGame]/[RiverpodGameMixin] 的初始化链。
  @override
  Future<void> onLoad() async {
    await super.onLoad();
    assembleScene();
    if (listenProviders) {
      _attachProviderSubscriptions();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (isMounted) _refreshFromProviders();
      });
    }
  }

  /// 每次挂载到 Flame 根组件树时、真正进入 children 前调用。
  ///
  /// 本游戏不在挂载阶段重复建立 Provider 订阅（订阅已在 [onLoad] 中
  /// 按 [listenProviders] 建立一次）；调用 `super.onMount()` 保证
  /// [FlameGame]/[RiverpodGameMixin] 的挂载钩子与 GameWidget 绑定正常执行。
  @override
  void onMount() {
    super.onMount();
  }

  /// 游戏层接管 Provider 订阅：状态变化时直接刷新场景组件。
  void _attachProviderSubscriptions() {
    if (_providerSubsAttached || widgetKey?.currentState == null) return;
    _providerSubsAttached = true;
    void push(_, _) => _refreshFromProviders();
    _providerSubs.addAll([
      ref.listenManual(duelBoardProvider, push),
      ref.listenManual(duelAttackProvider, push),
      ref.listenManual(duelStatusProvider, push),
      ref.listenManual(duelLpProvider, push),
      ref.listenManual(duelChainProvider, push),
      // selectProvider 通知时，呈现模式和候选集合可能还未失效。
      // 等本轮依赖通知结束再读取，避免首次连锁沿用上一题的高亮。
      ref.listenManual(selectProvider, (_, _) {
        scheduleMicrotask(() {
          if (_providerSubsAttached && isMounted) _refreshFromProviders();
        });
      }),
      // 手牌选中（操作菜单 HandMenu.sequence）也驱动手牌组件：只开菜单
      // 不会改 board/select，不订阅的话 applyState(selectedIndex) 永远拿旧
      // 值——选中高亮不跟手，selectedCardRect() 还会锚到上一张卡上。
      ref.listenManual(selectedHandSequenceProvider, push),
      ref.listenManual(cardConfirmProvider, push),
      ref.listenManual(duelRoomProvider.select((room) => room.selfType), push),
      ref.listenManual<DuelShuffleState>(duelShuffleProvider, (
        DuelShuffleState? prev,
        DuelShuffleState next,
      ) {
        if (prev?.handShuffleCount != next.handShuffleCount &&
            next.handShuffleCount != 0) {
          final myController = ref.read(duelBoardProvider).myController;
          if (next.handShufflePlayer == myController) {
            _selfHandShuffleTick = next.handShuffleCount;
          } else {
            _oppHandShuffleTick = next.handShuffleCount;
          }
        }
        _refreshFromProviders();
      }),
      ref.listenManual<DrawAnimationEvent?>(
        duelBoardProvider.select((s) => s.drawAnimationEvent),
        (DrawAnimationEvent? prev, DrawAnimationEvent? next) {
          if (next == null) {
            clearDrawQueue();
            return;
          }
          if (prev?.id == next.id) return;
          submitDrawEvent(next);
        },
      ),
    ]);
  }

  /// 从当前 Provider 状态刷新场景（保持在同一个同步调用内读取，避免混帧）。
  void _refreshFromProviders() {
    _commitState(
      board: ref.read(duelBoardProvider),
      attack: ref.read(duelAttackProvider),
      status: ref.read(duelStatusProvider),
      lp: ref.read(duelLpProvider),
      shuffle: ref.read(duelShuffleProvider),
      chain: ref.read(duelChainProvider),
      confirm: ref.read(cardConfirmProvider),
      selfIsDuelist: ref.read(duelRoomProvider).selfType.isDuelist,
      selectPromptMode: ref.read(selectPromptModeProvider),
      selectedHandSequence: ref.read(selectedHandSequenceProvider),
      selectableHandSequences: ref.read(inlineSelectableHandSequencesProvider),
      selectedHandSequences: ref.read(inlineSelectedHandSequencesProvider),
      selectedFieldKeys: ref.read(inlineSelectedFieldKeysProvider),
      selectableFieldKeys: ref.read(inlineSelectableFieldKeysProvider),
      placeTargetFieldKeys: ref.read(placeTargetFieldKeysProvider),
      activatableZoneKeys: ref.read(activatableZoneKeysProvider),
    );
  }

  /// 每次从父组件树移除前调用（退出房间、GameWidget 销毁或热重载）。
  ///
  /// 释放所有 Riverpod 手动订阅并复位订阅标记，避免已移除的 Game 继续
  /// 收到状态推送；最后调用 `super.onRemove()` 走完 Flame 移除链。
  @override
  void onRemove() {
    for (final sub in _providerSubs) {
      sub.close();
    }
    _providerSubs.clear();
    _providerSubsAttached = false;
    super.onRemove();
  }

  /// 父组件尺寸变化时由 Flame 调用（首次 onMount 前也会触发）。
  ///
  /// 本游戏是根 `FlameGame`，实际视口变化由 [onGameResize] 处理，
  /// 不缓存父级 maxSize，也不在这里重排场景；调用 `super` 保留传播链。
  @override
  void onParentResize(Vector2 maxSize) {
    super.onParentResize(maxSize);
  }

  /// 子组件增删时由 Flame 回调（场景组件由 [assembleScene] 挂到 World）。
  ///
  /// 本游戏不依赖 children 增删事件维护额外索引，组件生命周期由 World /
  /// Camera 组件树自治；调用 `super` 保持生命周期链完整。
  @override
  void onChildrenChanged(Component child, ChildrenChangeType type) {
    super.onChildrenChanged(child, type);
  }

  /// 每帧更新回调（[dt] 单位：秒）。
  ///
  /// [DuelFieldGame] 自身没有逐帧状态机：对局状态由 Provider 变化驱动
  /// 场景刷新，相机/HUD/特效的逐帧推进由挂载在 World / Viewport 下的
  /// 子组件完成。这里只调用 `super.update(dt)` 保留 Flame 的游戏根更新语义。
  @override
  void update(double dt) {
    super.update(dt);
    tickCameraShake(dt);
    if (isSceneReady &&
        attackState.battlePresentation?.isDirectAttack == true) {
      syncBattlePresentation();
    }
    _tickChainDepartureStage(dt);
  }

  /// 暂存中的卡：失败 BAN 停留计时、到期放行并补播飞牌动画。
  void _tickChainDepartureStage(double dt) {
    final result = _departureStage.tick(dt);
    if (result.displayChanged || result.failureChanged) {
      _chainOrders = buildChainOrderMaps(
        _departureStage.displayChains,
        boardState.myController,
      );
      _chainFailureMaps = _departureStage.failureMaps(boardState.myController);
    }
    if (isSceneReady && (result.displayChanged || result.failureChanged)) {
      fieldCardsComponent.rebuild();
      syncHandFans();
      emitAnchors();
    }
    for (final event in _departureStage.takeReleasedMoves()) {
      final mark = _departureStage.takeReleasedMark(event.id);
      if (isSceneReady && world.isLoaded) {
        playDeferredCardMove(
          event,
          chainFailure: mark?.failure,
          chainSequence: mark?.sequence,
        );
      }
    }
  }

  /// 每帧渲染入口。
  ///
  /// 背景透明由 [backgroundColor] 提供，实际绘制由 `super.render(canvas)`
  /// 进入 [FlameGame] 的相机/World 组件树完成；本游戏不在根节点直接绘制
  /// 任何内容，避免绕过 Camera 变换或破坏组件层叠顺序。
  @override
  void render(Canvas canvas) {
    super.render(canvas);
  }

  /// 更新页面兜底玩家列表。
  void updatePlayers(List<PlayerInfo> value) {
    players = value;
    if (listenProviders && _providerSubsAttached) _refreshFromProviders();
  }

  // ── 供场地组件 / mixin 直接读取的领域状态 ──
  Set<String> get inlineSelectedFieldKeys => _inlineSelectedFieldKeys;
  Set<String> get inlineSelectableFieldKeys => _inlineSelectableFieldKeys;
  Set<String> get placeTargetFieldKeys => _placeTargetFieldKeys;
  Set<String> get activatableZoneKeys => _activatableZoneKeys;
  Map<String, int> get chainOrderBySlotKey => _chainOrders.field;
  Map<String, ChainFailure> get chainFailureBySlotKey =>
      _chainFailureMaps.field;

  /// 展示用棋盘（场上槽位/手牌读取这里；选择/判定仍读权威 [boardState]）。
  DuelBoardState get displayBoardState => _departureStage.displayBoard;

  @override
  bool isDeferredMoveEvent(CardMoveEvent event) =>
      _departureStage.takeDeferredMoveEvent(event);
  List<PlayerInfo> get _effectivePlayers =>
      statusState.players.isNotEmpty ? statusState.players : players;

  String get selfName => teamDisplayName(
    boardState.teamOfEnginePlayer(boardState.myController, statusState.players),
    _effectivePlayers,
    fallback: '我方',
  );

  String get oppName => teamDisplayName(
    boardState.teamOfEnginePlayer(
      1 - boardState.myController,
      statusState.players,
    ),
    _effectivePlayers,
    fallback: '对方',
  );

  /// 提交一批状态输入 → 刷新派生视图并驱动组件；按旧快照的判等口径做
  /// 场地重建短路（HUD 计时/LP 数值等变化不触发全量槽位同步）。
  void _commitState({
    required DuelBoardState board,
    required DuelAttackState attack,
    required DuelStatusState status,
    required DuelLpState lp,
    required DuelShuffleState shuffle,
    required DuelChainState chain,
    required CardConfirmState confirm,
    required bool selfIsDuelist,
    required SelectPromptMode selectPromptMode,
    required int? selectedHandSequence,
    required Set<int> selectableHandSequences,
    required Set<int> selectedHandSequences,
    required Set<String> selectedFieldKeys,
    required Set<String> selectableFieldKeys,
    required Set<String> placeTargetFieldKeys,
    required Set<String> activatableZoneKeys,
  }) {
    final prevBoard = boardState;
    final prevAttack = attackState;
    final prevPhase = statusState.phase;
    final prevLp = lpState;
    final prevShuffle = shuffleState;
    final prevSelectedFieldKeys = _inlineSelectedFieldKeys;
    final prevSelectableFieldKeys = _inlineSelectableFieldKeys;
    final prevPlaceTargetFieldKeys = _placeTargetFieldKeys;
    final prevActivatableZoneKeys = _activatableZoneKeys;
    final prevChainField = _chainOrders.field;
    final prevChainFailureField = _chainFailureMaps.field;

    boardState = board;
    attackState = attack;
    statusState = status;
    lpState = lp;
    shuffleState = shuffle;
    chainState = chain;
    confirmState = confirm;
    _selfIsDuelist = selfIsDuelist;
    _selectPromptMode = selectPromptMode;
    _selectedHandSequence = selectedHandSequence;
    _inlineSelectableHandSequences = selectableHandSequences;
    _inlineSelectedHandSequences = selectedHandSequences;
    _inlineSelectedFieldKeys = selectedFieldKeys;
    _inlineSelectableFieldKeys = selectableFieldKeys;
    _placeTargetFieldKeys = placeTargetFieldKeys;
    _activatableZoneKeys = activatableZoneKeys;

    final displayBefore = _departureStage.displayBoard;
    final stageUpdate = _departureStage.update(board: board, chain: chain);
    _chainOrders = buildChainOrderMaps(
      _departureStage.displayChains,
      boardState.myController,
    );
    _chainFailureMaps = _departureStage.failureMaps(boardState.myController);

    final changed =
        boardState.myController != prevBoard.myController ||
        statusState.phase != prevPhase ||
        lpState.inDamageStep != prevLp.inDamageStep ||
        attackState.battlePresentation != prevAttack.battlePresentation ||
        shuffleState.selfDeckShuffleTick != prevShuffle.selfDeckShuffleTick ||
        shuffleState.oppDeckShuffleTick != prevShuffle.oppDeckShuffleTick ||
        shuffleState.selfExtraShuffleTick != prevShuffle.selfExtraShuffleTick ||
        shuffleState.oppExtraShuffleTick != prevShuffle.oppExtraShuffleTick ||
        boardState.summonEffectTick != prevBoard.summonEffectTick ||
        !identical(boardState.summonEffectEvent, prevBoard.summonEffectEvent) ||
        boardState.cardMoveTick != prevBoard.cardMoveTick ||
        !identical(boardState.cardMoveEvent, prevBoard.cardMoveEvent) ||
        boardState.selfDeck != prevBoard.selfDeck ||
        boardState.oppDeck != prevBoard.oppDeck ||
        !_sameFieldCards(prevBoard.fieldCards, boardState.fieldCards) ||
        !_sameZoneCodes(prevBoard, boardState) ||
        !setEquals(prevSelectedFieldKeys, _inlineSelectedFieldKeys) ||
        !setEquals(prevSelectableFieldKeys, _inlineSelectableFieldKeys) ||
        !setEquals(prevPlaceTargetFieldKeys, _placeTargetFieldKeys) ||
        !setEquals(prevActivatableZoneKeys, _activatableZoneKeys) ||
        !mapEquals(prevChainField, _chainOrders.field) ||
        !mapEquals(prevChainFailureField, _chainFailureMaps.field) ||
        stageUpdate.displayChanged ||
        stageUpdate.failureChanged ||
        !identical(displayBefore, _departureStage.displayBoard);

    _applySceneChanges(changed: changed);
  }

  void _applySceneChanges({required bool changed}) {
    if (!isSceneReady) return;
    if (world.isLoaded) {
      if (changed) fieldCardsComponent.rebuild();
      phaseRailComponent.notifyStateChanged();
    }
    syncHandFans();
    if (changed) emitAnchors();
    _syncLpToast();
    syncVfxState();
  }

  void _syncLpToast() {
    final tick = lpState.lpChangeTick;
    if (tick < _lastLpChangeTick) {
      // 新对局（tick 归零回退）：清空未播完的 toast。
      selfLpComponent.reset();
      oppoLpComponent.reset();
    } else if (tick > _lastLpChangeTick) {
      final event = lpState.lpChangeEvent;
      if (event != null) {
        final isSelf = event.player == boardState.myController;
        (isSelf ? selfLpComponent : oppoLpComponent).show(event);
        (isSelf ? selfStatusComponent : oppStatusComponent).flash(
          heal: event.kind == LpChangeKind.recover,
        );
      }
    }
    _lastLpChangeTick = tick;
  }

  static const _zoneCodeKeys = [
    'self_grave',
    'opp_grave',
    'self_extra',
    'opp_extra',
    'self_removed',
    'opp_removed',
  ];

  static bool _sameFieldCards(
    Map<String, FieldCard> a,
    Map<String, FieldCard> b,
  ) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (!b.containsKey(entry.key) || !identical(entry.value, b[entry.key])) {
        return false;
      }
    }
    return true;
  }

  static bool _sameZoneCodes(DuelBoardState a, DuelBoardState b) {
    for (final key in _zoneCodeKeys) {
      if (!listEquals(a.getZoneCodes(key), b.getZoneCodes(key))) return false;
    }
    return true;
  }

  /// 将当前状态直接推给双方手牌组件（不再创建/保存手牌快照对象）。
  ///
  /// 手牌显示所需的字段来自 board/confirm/select/chain 与手牌洗切本地
  /// tick；这里只做一次解析并交给 [HandFanComponent.applyState] 做差量更新。
  @override
  void syncHandFans() {
    if (!isSceneReady) return;
    final inlineActive = _selectPromptMode == SelectPromptMode.inline;
    final my = boardState.myController;
    final opp = 1 - my;
    final confirmedOnSelf =
        confirmState.confirmedHandOwner == my &&
        confirmState.confirmedHandSequences.isNotEmpty;
    final confirmedOnOpp =
        confirmState.confirmedHandOwner != my &&
        confirmState.confirmedHandSequences.isNotEmpty;
    // 展示手牌 = 权威手牌 + 连锁暂存插回的发动卡：业务下标（选中/高亮/
    // 勾选）仍来自权威快照，需要映射到展示下标后喂给手牌栏。
    final shown = _departureStage.displayBoard;
    Set<int> mapIndices(Iterable<int> source, int controller) => {
      for (final i in source) _departureStage.displayHandIndex(controller, i),
    };
    final selected = _selectedHandSequence;
    final highlightedSelf = confirmedOnSelf
        ? confirmState.confirmedHandSequences
        : inlineActive
        ? _inlineSelectableHandSequences
        : const <int>{};
    final checkedSelf = inlineActive
        ? _inlineSelectedHandSequences
        : const <int>{};
    final highlightedOpp = confirmedOnOpp
        ? confirmState.confirmedHandSequences
        : const <int>{};
    handFanSelfComponent.applyState(
      codes: shown.selfHand,
      faceUp: _selfIsDuelist,
      selectedIndex: selected == null
          ? null
          : _departureStage.displayHandIndex(my, selected),
      highlightedIndices: mapIndices(highlightedSelf, my),
      checkedIndices: mapIndices(checkedSelf, my),
      chainOrderByIndex: _chainOrders.selfHand,
      chainFailureByIndex: _chainFailureMaps.selfHand,
      shuffleTick: _selfHandShuffleTick,
    );
    handFanOppComponent.applyState(
      codes: shown.opponentHand,
      faceUp: false,
      selectedIndex: null,
      highlightedIndices: mapIndices(highlightedOpp, opp),
      checkedIndices: const {},
      chainOrderByIndex: _chainOrders.oppHand,
      chainFailureByIndex: _chainFailureMaps.oppHand,
      shuffleTick: _oppHandShuffleTick,
    );
  }

  void setLayoutSpec(DuelRoomLayoutSpec spec) {
    if (_layoutSpec == spec) return;
    _layoutSpec = spec;
    if (!hasLayout) return;
    applyImmersiveCamera();
    relayoutHandBars();
    emitAnchors();
  }

  @override
  Future<ui.Image?> loadCardImage(int code) =>
      CardImageLoader.I.load(code, targetWidth: _fieldCardDecodeWidth);

  static const int _fieldCardDecodeWidth = CardImageLoader.fieldDecodeWidth;

  /// 调试模式热重载时由 Flame 调用。
  ///
  /// 先调用 `super.onHotReload()` 让 Flame 广播给子组件，再重新执行
  /// [assembleScene] 以重建/重新挂载场景组件并重新 prime 特效游标；
  /// Provider 订阅在 [onLoad] 已存在且不重建，因此不会重复注册。
  @override
  void onHotReload() {
    super.onHotReload();
    assembleScene();
  }

  /// 顶层画布（窗口/方向/分屏）尺寸变化时由 Flame 调用。
  ///
  /// 先由 `super.onGameResize(size)` 向下广播给全部挂载组件；随后本游戏
  /// 重新应用沉浸式相机适配、按新的视口/安全区重排双方手牌栏，并在
  /// 已加载时重新上报 Flutter 菜单/HUD 锚点。
  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    applyImmersiveCamera();
    relayoutHandBars();
    if (isLoaded) emitAnchors();
  }
}
