import 'dart:async';

import 'package:biz/duel/field/card_confirm_provider.dart';
import 'package:biz/duel/field/duel_card_info_provider.dart';
import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/duel/states/duel_board_state.dart';
import 'package:biz/duel/field/duel_chain_provider.dart';
import 'package:biz/duel/field/action_menu_provider.dart';
import 'package:biz/duel/states/action_menu_state.dart';
import 'package:biz/duel/field/duel_status_provider.dart';
import 'package:biz/duel/field/inspector_provider.dart';
import 'package:biz/duel/field/inspector_provider.dart';
import 'package:biz/duel/states/duel_status_state.dart';
import 'package:biz/duel/states/inspector_state.dart';
import 'package:biz/duel/field/random_event_provider.dart';
import 'package:biz/duel/states/random_event_state.dart';
import 'package:biz/duel/field/select_provider.dart';
import 'package:biz/duel/chat/duel_chat_provider.dart';
import 'package:biz/duel/field/duel_log_provider.dart';
import 'package:biz/duel/states/duel_notice.dart';
import 'package:biz/widgets/random_event_overlay.dart';
import 'package:biz/widgets/notice_toast.dart';
import 'package:biz/duel/states/duel_menu.dart';
import 'package:biz/util/field_zone_key.dart' show parseZoneKey, zoneKeyOf;
import 'package:biz/duel/states/playmat_resolved_action.dart';
import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:duel_room3/field/widgets/inspector/multi_card_inspector.dart';
import 'package:duel_room3/field/widgets/log_drawer.dart';
import 'package:duel_room3/field/widgets/observer_waiting_chip.dart';
import 'package:duel_room3/field/widgets/top_bar/top_bar.dart';
import 'package:duelink/duelink.dart';
import 'package:flame_riverpod/flame_riverpod.dart';
import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:duel_room3/field/util/hud.dart';
import '../util/duel_room_exit.dart';
import 'widgets/top_bar/top_bar.dart';
import 'widgets/inspector/card_detail_inspector.dart';
import 'widgets/confirm/confirm_cards_dialog.dart';
import 'widgets/confirm/confirm_floating_card.dart';
import 'widgets/cyber_overlay.dart';
import 'widgets/field_relation_overlay_3d.dart';
import 'duel_select_overlay.dart';
import 'models/camera_shot.dart';
import 'models/card_menu_request.dart';
import 'widgets/menus/card_menu_overlay.dart';
import '../theme/hud_theme.dart';
import 'widgets/opponent_waiting_pill.dart';
import 'widgets/phase_banner.dart';
import 'widgets/turn_order_hint.dart';
import 'components/hand_fan/hand_fan_geometry.dart';
import 'duel_3d_game.dart';
import '../theme/cyber_skin.dart';
import 'components/phase_rail/phase_rail_geometry.dart';
import 'widgets/menus/hud_action.dart';
import 'package:biz/duel/states/select_state.dart';

/// 中立座位称谓：观战者没有「我方 / 对方」的立场，改用 ENG-1 / ENG-2
/// 指代引擎玩家编号。
///
/// 观战者视角下 `board.myController` 恒为 1，`selfLp` / `opponentLp`
/// 只是座位对齐的副产品——沿用「我方 / 对方」会把屏幕左侧的玩家
/// 说成「我方」，纯属误导。决斗者仍沿用「我方 / 对方」。
String seatLabel(int enginePlayer, {required bool isDuelist}) =>
    isDuelist ? (enginePlayer == 0 ? '我方' : '对方') : 'ENG-${enginePlayer + 1}';

/// 3D 决斗场地页：flame_3d 场景 + MDPro3 风格 HUD 叠层。
///
/// **自己创建并持有 [Duel3DGame]**（见 [_DuelFieldPage3DState._ensureGame]）。
/// 页面之间不共享 3D 实例：房间页用 [TabBarView] 切「等候 → 加载 → 场地」，
/// 而 `TabBarView` 底层是不保活的 `PageView`，跨页传递实例会踩到 flame
/// 「同一 `Game` 不能被两个 `GameWidget` 同时持有」的单值约束
/// （`Game._gameRenderBox`）。让本页独占装配，链路最简单。
class DuelFieldPage3D extends ConsumerStatefulWidget {
  const DuelFieldPage3D({super.key, required this.players, this.onSceneReady});

  final List<PlayerInfo> players;

  /// 3D 场景首帧就绪（GPU 预载 + 场景装配都完成）时回调一次。
  final VoidCallback? onSceneReady;

  @override
  ConsumerState<DuelFieldPage3D> createState() => _DuelFieldPage3DState();
}

class _DuelFieldPage3DState extends ConsumerState<DuelFieldPage3D> {
  Duel3DGame? _game;
  final _gameWidgetKey = GlobalKey<RiverpodAwareGameWidgetState<Duel3DGame>>();
  bool _logDrawerOpen = false;

  /// 当前预设机位（右侧工具栏「机位」按钮循环切换）。
  CameraPreset _cameraPreset = CameraPreset.overview;

  /// 最后一次点击的坐标（**3D 画布局部逻辑像素**，与卡片菜单 overlay 同一坐标系）。
  Offset? _lastTapPosition;

  /// 点击判定：按下点 + 按下时间（Listener 自己算「点」还是「拖」）。
  Offset? _tapDownAt;
  Duration _tapDownTime = Duration.zero;

  /// 当前要播的阶段过场（F03 横幅）。`null` = 还没收到过
  /// `MSG_NEW_PHASE`，此时不挂横幅——否则开局会先闪一张假过场。
  ///
  /// 只在 `board.phase` **变化**时赋值：同阶段的重建不能让横幅重播。
  DuelPhase? _bannerPhase;

  /// 阶段横幅是否正在播（从赋值起算 `PhaseBanner.duration`）。
  ///
  /// 用来把先后攻提示（F18）排到过场之后：两张卡都是居中的，同时上屏
  /// 会正面叠在一起（横幅还压在提示大字上）。开局 `MSG_START` 给出
  /// `isFirstTurn` 与第一条 `MSG_NEW_PHASE` 几乎同时到达，这个点必然会撞。
  bool _bannerPlaying = false;
  Timer? _bannerTimer;

  /// 先后攻提示（F18）是否已经展示并淡出。只播一次。
  bool _turnHintDismissed = false;

  Duel3DGame get _gameOrThrow => _game!;

  /// 战场拆成四个子 provider 后按字段归属取值（build 里另有局部订阅）：
  /// board=场地事实 / hud=LP·阶段·计时 / effect·chain 由 3D 播放层订阅。
  DuelBoardState get _board => ref.read(duelBoardProvider);

  /// 卡信息加载/缓存另立 provider。
  DuelCardInfoNotifier get _cardInfoN =>
      ref.read(duelCardInfoProvider.notifier);
  SelectState get _select => ref.read(selectProvider);
  SelectNotifier get _selectN => ref.read(selectProvider.notifier);
  InspectorState get _overlay => ref.read(inspectorProvider);
  DuelStatusState get _statusState => ref.read(duelStatusProvider);
  InspectorNotifier get _overlayN => ref.read(inspectorProvider.notifier);

  /// 确认弹窗/菜单/战报/聊天的 notifier：回调里多处调用，统一收在这里。
  ActionMenuNotifier get _menuN => ref.read(actionMenuProvider.notifier);
  DuelLogNotifier get _logN => ref.read(duelLogProvider.notifier);
  DuelChatNotifier get _chatN => ref.read(duelChatProvider.notifier);
  CardConfirmNotifier get confirmN => ref.read(cardConfirmProvider.notifier);
  DuelCardInfoNotifier get cardInfoN => ref.read(duelCardInfoProvider.notifier);

  /// 派生值：同一帧内多处读同一份派生结论，抽出来避免重复求值。
  SelectPromptMode get _promptMode => ref.read(selectPromptModeProvider);
  List<PlaymatResolvedAction> get _phaseActions =>
      ref.read(phaseActionsProvider);
  Set<String> get _placeTargets => ref.read(placeTargetFieldKeysProvider);
  List<ActionMenuEntry> get _fieldMenuEntries =>
      ref.read(fieldActionMenuProvider);
  List<ActionMenuEntry> get _handMenuEntries =>
      ref.read(handActionMenuProvider);

  bool _gpuReady = false;
  Object? _gpuError;

  /// 场景首帧就绪是否已回调过（保证只回调一次）。
  bool _sceneReadyNotified = false;

  /// 就绪回调是否已经排进帧后队列（避免 loadingBuilder 每帧重复排队）。
  bool _warmingScheduled = false;

  /// 手势容器坐标基准（取它自己的 RenderBox，而非外层页面容器——
  /// 树结构变化时后者会静默错位）。
  final GlobalKey _gameAreaKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _initGpu();
    // 赛博演出开关是全局持久化偏好；恢复后 3D 组件每帧读取，
    // 不需要重建 GameWidget。
    unawaited(CyberSkin.restore());
  }

  @override
  void dispose() {
    _bannerTimer?.cancel();
    _game?.detachPlayback();
    super.dispose();
  }

  /// 播一次阶段过场，并在 `PhaseBanner.duration` 内挡住先后攻提示。
  void _playBanner(DuelPhase phase) {
    _bannerTimer?.cancel();
    setState(() {
      _bannerPhase = phase;
      _bannerPlaying = true;
    });
    _bannerTimer = Timer(PhaseBanner.duration, () {
      if (!mounted) return;
      // 播完连 `_bannerPhase` 一起清掉：横幅留在 Stack 里当「零尺寸占位」
      // 时，一旦前后子节点增减（打开多卡检查器等），按位置复用会把它当成
      // 新元素 → initState → 又播一次过场。
      setState(() {
        _bannerPlaying = false;
        _bannerPhase = null;
      });
    });
  }

  /// 先预载 shader（GpuBackend）再挂载 GameWidget，避免首帧
  /// 材质初始化竞态（Failed to initialize ShaderLibrary）。
  /// 失败进错误态（可重试；ensureGpuBackend 失败后会复位缓存）。
  ///
  /// 预载完只算「GPU 能用」；要等 GameWidget 真正上屏出过一帧
  /// （[_markSceneReady]）才算场景就绪。
  void _initGpu() {
    Duel3DGame.ensureGpuBackend()
        .then((_) {
          if (!mounted) return;
          setState(() => _gpuReady = true);
        })
        .catchError((Object e) {
          if (mounted) setState(() => _gpuError = e);
        });
  }

  /// 创建 3D 实例并接上状态桥（幂等：`build` 每帧调用）。
  ///
  /// 场地页挂载时已 `RoomInDuel`，`myController` 由 `MSG_START` 的
  /// `playerType` 确定——`selfType` 锚定的是 `mySeat` 而非 controller，
  /// 这里不做二次推断，直接用 board 已解析的结果。
  void _ensureGame() {
    if (_game != null) return;
    final board = _board;
    final game = Duel3DGame(myController: board.myController);
    game.onSlotTap = _handleSlotTap;
    game.onTapLocal = (localPosition) {
      // 菜单锚点：把 3D 场景内的点击坐标换算成全局坐标。
      final box = _gameAreaKey.currentContext?.findRenderObject();
      if (box is RenderBox) _lastTapPosition = box.localToGlobal(localPosition);
    };
    game.onFieldCardTap = _handleFieldCardTap;
    game.onHandCardTap = _handleHandCardTap;
    // 副操作（右键）：直接检视，不弹菜单（对齐 room1 的手感）。
    game.onHandCardSecondaryTap = (_, code) => _inspectCardMut(code);
    game.onFieldCardSecondaryTap = (zoneKey) {
      final card = _board.fieldCards[zoneKey];
      if (card != null) _inspectCardMut(card.code);
    };
    game.onOpponentHandTap = _handleOpponentHandTap;
    // 点导轨某一行 = 请求推进到该阶段（只能往前走，具体由服务端裁决）：
    // 直接复用协议已经算好的「阶段动作」，不自己拼命令。
    game.onPhaseTap = (phaseIndex) {
      // 当前阶段属 hud 子状态（导轨只用来判断「能不能往前走」）。
      final current = PhaseRailGeometry.indexOf(_statusState.phase);
      if (phaseIndex <= current) return;
      final targetKind = _phaseKindForIndex(phaseIndex);
      if (targetKind == null) return;
      // 协议只提供“当前窗口允许进入的阶段”动作：主阶段是 BP/EP，
      // 战斗阶段是 M2/EP。按点击行选择对应动作，而不是永远取第一个。
      PlaymatResolvedAction? action;
      for (final candidate in _phaseActions) {
        if (candidate.kind == targetKind) {
          action = candidate;
          break;
        }
      }
      if (action == null) return;
      _menuN.close();
      _selectN.respondCurrentCommand(action.response);
    };
    _game = game;
  }

  /// 导轨行 → 协议阶段动作类别。DP/SP/M1 是已经过的自动阶段，
  /// 只能通过 BP/M2/EP 三个动作推进。
  static PlaymatResolvedActionKind? _phaseKindForIndex(int index) {
    if (index < 0 || index >= PhaseRailGeometry.phases.length) return null;
    return switch (PhaseRailGeometry.phases[index]) {
      DuelPhase.bp => PlaymatResolvedActionKind.toBattlePhase,
      DuelPhase.m2 => PlaymatResolvedActionKind.toMainPhase2,
      DuelPhase.ep => PlaymatResolvedActionKind.toEndPhase,
      _ => null,
    };
  }

  /// 场景首帧已上屏：通知外部（可为 null）。
  void _markSceneReady() {
    if (_sceneReadyNotified) return;
    _sceneReadyNotified = true;
    widget.onSceneReady?.call();
  }

  /// GameWidget 首帧装配中的探针（见 [GameWidget.loadingBuilder]）。
  ///
  /// 第一次被调用说明「已经挂上树、开始装配」，本帧之后场景就是可看的，
  /// 于是在帧后回调 [_markSceneReady]。用标志位保证只排一次队。
  void _onWarming() {
    if (_warmingScheduled || _sceneReadyNotified) return;
    _warmingScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _markSceneReady();
    });
  }

  // ───────────────────────── 交互 ─────────────────────────

  /// 场上卡点击：牌堆区（墓地/除外/额外卡组）打开卡片浏览器，
  /// 其余（怪兽/魔陷/场地魔法/额外怪兽区）弹卡片检查器 + 动作条。
  void _handleFieldCardTap(String zoneKey) {
    // 牌堆区即使有牌（只渲染最上面那张）也走浏览器，方便翻整叠。
    final pileLabel = _pileSlotLabel(zoneKey);
    if (pileLabel != null) {
      _overlayN.openMultiCardInspector(pileLabel);
      return;
    }
    final fieldCard = _board.fieldCards[zoneKey];
    if (fieldCard != null && _promptMode == SelectPromptMode.inline) {
      // 作答交给 Notifier；未命中候选项时仍检视卡片。
      _selectN.respondSelect(fieldCard.zoneKey);
      _inspectCardMut(fieldCard.code);
      return;
    }
    if (fieldCard == null) return;
    _inspectCardMut(fieldCard.code);
    // 每次点卡都重新弹菜单（popover 点空白处就关，再点同一张卡应当是
    // 再次打开，而不是被当成「开关」关掉。
    _menuN.openField(fieldCard);
    _openCardMenuOverlay(
      title: _cardTitleOf(fieldCard.code),
      entries: _fieldMenuEntries,
      fallbackCode: fieldCard.code,
      zoneKey: fieldCard.zoneKey,
    );
  }

  /// 地砖点击 → 放置选择 / 区域检视。
  void _handleSlotTap(String slotId) {
    // 放置选择窗口：点击可放置槽位直接回包
    if (_placeTargets.contains(slotId)) {
      _selectN.respondSelectPlaceKey(slotId);
      return;
    }
    // 可浏览区域（墓地/额外/除外）：槽位 id 现在可能是 key
    // （controller_zone_sequence），统一翻译成浏览器要的 label。
    final pileLabel = _pileSlotLabel(slotId);
    if (pileLabel != null) {
      _overlayN.openMultiCardInspector(pileLabel);
    }
  }

  /// 牌堆区（墓地 / 除外 / 额外卡组）→ 浏览器用的 label；其余返回 null。
  ///
  /// 入参既可以是 label（`self_grave`），也可以是槽位 key
  /// （`0_16_0`，controller_zone_sequence）——点击链路两种都会传进来。
  String? _pileSlotLabel(String idOrKey) {
    final parsed = parseZoneKey(idOrKey);
    if (parsed == null) return _isBrowsableZone(idOrKey) ? idOrKey : null;
    final prefix = parsed.controller == _board.myController ? 'self' : 'opp';
    final suffix = switch (parsed.zone) {
      CARD_ZONE_GRAVE => 'grave',
      CARD_ZONE_REMOVED => 'removed',
      CARD_ZONE_EXTRA => 'extra',
      _ => null,
    };
    return suffix == null ? null : '${prefix}_${suffix}';
  }

  static bool _isBrowsableZone(String slotId) => switch (slotId) {
    'self_grave' ||
    'opp_grave' ||
    'self_removed' ||
    'opp_removed' ||
    'self_extra' ||
    'opp_extra' => true,
    _ => false,
  };

  void _handleHandCardTap(int sequence, int code) {
    if (_promptMode == SelectPromptMode.inline) {
      // 作答交给 Notifier；未命中候选项时仍检视卡片。
      _selectN.respondSelect(
        zoneKeyOf(_board.myController, CARD_ZONE_HAND, sequence),
      );
      _inspectCardMut(code);
      return;
    }
    unawaited(_cardInfoN.ensureCardInfo(code));
    // 顺序不能反：handActionMenuProvider 的条目由「菜单锚点 + 当前窗口」
    // 派生，必须先 openHand 再读，否则读到的永远是空表（菜单点了不出来）。
    _menuN.openHand(sequence);
    _overlayN.applyInspect(code, _cardInfoN.getCardInfo(code));
    final entries = _handMenuEntries;
    if (entries.isEmpty) {
      _logN.showNotice('这张手牌当前没有可执行的操作', kind: DuelNoticeKind.info);
    }
    _openCardMenuOverlay(
      title: _cardTitleOf(code),
      entries: entries,
      fallbackCode: code,
      // 手牌：交给 3D 侧每帧重投影锚点，扇形重排时菜单跟着卡走。
      handIndex: sequence,
    );
  }

  /// 对方手牌点击：卡号可知（公开手牌/观战视角）就弹检查器，否则忽略。
  void _handleOpponentHandTap(int sequence, int code) {
    if (code <= 0) return;
    _inspectCardMut(code);
  }

  void _inspectCardMut(int code) {
    if (code <= 0) return;
    unawaited(_cardInfoN.ensureCardInfo(code));
    _overlayN.applyInspect(code, _cardInfoN.getCardInfo(code));
  }

  /// 区域浏览面板点卡：先确保卡信息在缓存里（卡名/详情可用），再把
  /// 「选中 + 检视」交给 overlay 子状态；后续动作经面板动作条回包应答。
  void _inspectMultiCardEntry(MultiCardEntry entry) {
    final code = entry.code;
    unawaited(_cardInfoN.ensureCardInfo(code));
    _overlayN.applyMultiCardCardInspect(
      entry.sequence,
      code,
      _cardInfoN.getCardInfo(code),
    );
  }

  /// 卡片菜单（flame overlay 版）。
  ///
  /// 3D 侧只记录「要显示什么 + 锚在哪」，真正的 widget 是页面注册的
  /// overlay（[Duel3DGame.cardMenuOverlay]）。这样做同时解决两个老问题：
  /// 1. showMenu / MenuAnchor 是 popover，位置定死，手牌重排后会和卡片脱节；
  /// 2. popover 依赖 Overlay/Navigator，在 GameWidget 上抢手势时容易「点了没菜单」。
  ///
  /// [handIndex] 非空时，3D 侧每帧重投影该卡的位置并更新锚点，菜单会跟着
  /// 扇形一起移动。
  void _openCardMenuOverlay({
    required String title,
    required List<ActionMenuEntry> entries,
    required int fallbackCode,
    int? handIndex,
    String? zoneKey,
  }) {
    final game = _game;
    if (game == null) return;
    final box = _gameAreaKey.currentContext?.findRenderObject();
    if (entries.isEmpty) return;
    // 菜单栏紧贴卡片上方：锚点取「卡片顶边中点」的屏幕矩形，而不是点按
    // 位置（点卡边缘时菜单会偏到一边，也压住卡面）。取不到投影才退回点按
    // 位置 / 画布中心。
    Offset? anchor;
    double? cardBottom;
    if (box is RenderBox) {
      final rect = handIndex != null
          ? game.handCardScreenRect(handIndex, box.size)
          : zoneKey != null
          ? game.fieldCardScreenRect(zoneKey, box.size)
          : null;
      if (rect != null) {
        anchor = Offset(rect.center.dx, rect.top);
        cardBottom = rect.bottom;
      }
    }
    anchor ??=
        _lastTapPosition ??
        (box is RenderBox
            ? box.localToGlobal(box.size.center(Offset.zero))
            : null);
    if (anchor == null) return;
    game.openCardMenu(
      CardMenuRequest(
        title: title,
        entries: entries,
        anchor: anchor,
        cardBottom: cardBottom,
        handIndex: handIndex,
      ),
    );
  }

  /// 卡名（拿不到卡信息时退回卡号）。
  String _cardTitleOf(int code) {
    final name = _cardInfoN.getCardInfo(code)?.name;
    return name == null || name.isEmpty ? 'Card #' + code.toString() : name;
  }

  void _cancelOperation() {
    if (_select.inlineSelectedCount > 0) {
      _selectN.cancelSelect();
      return;
    }
    _overlayN.clearLocalUi();
    if (_overlay.showInspector) _overlayN.dismissInspector();
  }

  /// 顶部浮动确认卡的定位：owner == myController 时视为己方（底部手牌上方），
  /// 否则视为对方（顶部）。room3 无 room1 的 fieldAnchors 锚点，这里用固定
  /// 偏移贴近对应半场（右 150 避开右侧 LP 条 / 阶段轨道）。
  ///
  /// 偏移按设计 px 给、乘 [scale]；**卡片本身不缩放**——它是「看清楚这是
  /// 哪张牌」的阅读面，收到 0.42 倍就失去意义了。
  Widget _buildFloatPreview(
    WidgetRef ref, {
    required int owner,
    required bool isExtra,
    required List<int> codes,
    required int index,
    required double scale,
  }) {
    // 下标越界（codes 变短等瞬态）时不渲染，避免 RangeError。
    if (index >= codes.length) return const SizedBox.shrink();
    final isSelf = owner == _board.myController;
    return Positioned(
      top: isSelf ? null : 120 * scale,
      bottom: isSelf ? 180 * scale : null,
      right: 150 * scale,
      child: ConfirmFloatingCard(
        codes: codes,
        currentIndex: index,
        title: isExtra ? '额外卡组顶部' : '卡组顶部',
        cardNameBuilder: (code) =>
            cardInfoN.getCardInfo(code)?.name ?? 'Card #$code',
        onDismiss: confirmN.dismissConfirmPanel,
      ),
    );
  }

  // ───────────────────────── 构建 ─────────────────────────

  @override
  Widget build(BuildContext context) {
    _ensureGame();
    final game = _gameOrThrow;
    // 本页浮层同时消费场地事实（控制者/连锁）、双方状态（回合/计时）与
    // 连锁栈：分别订阅对应子 provider（不再订阅整份快照）。
    final board = ref.watch(duelBoardProvider);
    // 只订阅本页真正渲染的字段（当前行动方 / 双方计时）：
    // LP、阶段、胜负都由 3D HUD 与结算层各自消费，页面级整订阅会让
    // 每一次 LP 变动和每秒倒计时都重建整个页面树。
    final hud = ref.watch(
      duelStatusProvider.select(
        (s) => (s.currentPlayer, s.selfTimeLeft, s.opponentTimeLeft),
      ),
    );
    final chain = ref.watch(duelChainProvider);
    final overlay = ref.watch(inspectorProvider);
    final select = ref.watch(selectProvider);
    // match 比分：房间状态累计的跨局战绩。观战者不计分，第 1 局（0:0）也不显示。
    final room = ref.watch(duelRoomProvider);
    // 观战者没有立场：比分不显示，「我方 / 对方」也要换成中性称谓。
    final isDuelist = room.selfType.isDuelist;
    final isMyTurn = hud.$1 == board.myController;
    // 导轨点击切阶段：只有决斗者本人在自己回合才能点（观战者/对方回合禁点）。
    _game?.canTapPhase = isDuelist && isMyTurn;
    // 观战者的 isMyTurn 没有「轮到我」的含义，只表示「当前行动方是否
    // 那个座位对齐出来的 myController」；提示语必须中性化。
    //
    // 我方/对方的名牌与座位文案已经搬到 3D HUD（`Duel3DGame` 的
    // `selfLabel` / `oppLabel`，由 `DuelStatePlayback._syncHud` 直接喂），这里
    // 只留「对方行动中」提示用得到的 oppSeatLabel。
    final oppSeatLabel = seatLabel(
      1 - board.myController,
      isDuelist: isDuelist,
    );
    final canCancel =
        ref.watch(anyOverlayOpenProvider) ||
        overlay.showInspector ||
        select.inlineSelectedCount > 0;

    // 阶段过场：只在协议阶段真正变化时重播。`idle` 是「还没开打」，
    // 映射出来的抽卡阶段不播，避免开局先闪一张假过场。
    // 放在 build 里的 ref.listen 只注册一次，不会因重建重复订阅。
    // 只需要 phase 一个字段：select 到 hud 子状态即可，订阅整份快照会
    // 让 LP/计时的变化也走进来。
    ref.listen(duelStatusProvider.select((s) => s.phase), (prev, next) {
      if (prev == null || prev == next) return;
      if (next == DuelPhase.idle) return;
      _playBanner(next == DuelPhase.idle ? DuelPhase.dp : next);
    });

    final hudTimer = formatDuelTimer(isMyTurn ? hud.$2 : hud.$3);
    // 倒计时呈现在场地中央（两块额外怪兽区之间），不在右上工具栏。
    if (_game != null) _game!.setTimer(hudTimer, mine: isMyTurn);
    // HUD 缩放基准：`s = 屏高 / 900`，与 [PhaseBanner]、[TopBar] 同一条。
    //
    // 页面上所有**常驻浮层**（手牌扇形、区域计数条、连锁徽章、比分、等待
    // 提示、取消按钮、先后攻提示、浮动确认卡的偏移）都乘它，别写死像素——
    // 设计稿是 1600×900 一张画布，手机上高度只有 ~377dp，s≈0.42；混进一套
    // 未缩放的元素就会明显比 HUD 大一圈（实机上柜台计数条曾比名牌大 2.4 倍）。
    //
    // 例外（刻意不缩）：**阅读 / 交互面**——操作条 ActionBar、卡片详情
    // CardDetailInspector、浮动确认卡本体、区域浏览器、各类弹窗。它们要看清牌面、
    // 要能点中，收到 0.42 倍直接失效。
    final hudScale = hudScaleOf(context);

    return ColoredBox(
      color: HudTheme.bgDeep,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 3D 场景（含手势）；GPU 未就绪时显示加载，初始化失败给重试。
          if (_gpuError != null)
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.error_outline,
                    color: HudTheme.danger,
                    size: 40,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '3D 渲染初始化失败',
                    style: HudTheme.body.copyWith(color: HudTheme.textPrimary),
                  ),
                  const SizedBox(height: 4),
                  Text('$_gpuError', style: HudTheme.caption),
                  const SizedBox(height: 12),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: HudTheme.cyanDim,
                    ),
                    onPressed: () {
                      setState(() => _gpuError = null);
                      _initGpu();
                    },
                    child: const Text('重试'),
                  ),
                ],
              ),
            )
          else if (!_gpuReady)
            const Center(child: CircularProgressIndicator(color: HudTheme.cyan))
          else
            Positioned.fill(
              // 点击用 Listener 收**原始指针事件**再自己判定，而不是
              // GestureDetector：GameWidget 内部的 RenderGameWidget 以
              // opaque 参与命中测试，页面级的 tap 识别器在部分设备/输入法下
              // 抢不到手势竞技场，表现为「点卡完全没反应」。
              // Listener 不参与竞技场，只要子树命中就能收到 down/up。
              //
              // 外面再套一层 MouseRegion：3D 场地是透视投影、卡又小，没有
              // hover 反馈时「点了没反应」无法自查（room1 的 2D 场地有完整的
              // MouseRegion + hover 高亮）。指针形状随命中目标切换成手型。
              child: ValueListenableBuilder<bool>(
                valueListenable: game.hoverInteractive,
                builder: (context, hoverInteractive, child) => MouseRegion(
                  cursor: hoverInteractive
                      ? SystemMouseCursors.click
                      : SystemMouseCursors.basic,
                  onHover: (event) => game.handleHover(
                    event.localPosition,
                    Size(game.size.x, game.size.y),
                  ),
                  onExit: (_) => game.clearHover(),
                  child: child,
                ),
                child: Listener(
                  key: _gameAreaKey,
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (event) {
                    // 右键 / 辅助点击：直接检视目标卡，不参与主点击的
                    // 按下-抬起判定（否则会同时弹出操作菜单）。
                    if (event.buttons == kSecondaryMouseButton) {
                      final secBox =
                          _gameAreaKey.currentContext?.findRenderObject()
                              as RenderBox?;
                      if (secBox != null) {
                        game.handleSecondaryTap(
                          event.localPosition,
                          secBox.size,
                        );
                      }
                      return;
                    }
                    _tapDownAt = event.localPosition;
                    _tapDownTime = event.timeStamp;
                    // 按下即给一次按压反馈：不等服务端回包，避免「点了像没点」。
                    game.pressAt(
                      event.localPosition,
                      Size(game.size.x, game.size.y),
                    );
                  },
                  onPointerUp: (event) {
                    final down = _tapDownAt;
                    _tapDownAt = null;
                    if (down == null) return;
                    // 手指移动超过 12 逻辑像素按拖拽处理（环视相机由别处管）。
                    if ((event.localPosition - down).distance > 12) return;
                    final elapsed = event.timeStamp - _tapDownTime;
                    if (elapsed > const Duration(milliseconds: 500)) return;
                    final box =
                        _gameAreaKey.currentContext?.findRenderObject()
                            as RenderBox?;
                    if (box == null) return;
                    // 菜单 overlay 与 3D 画布是同一坐标系（这块 Listener 的局部
                    // 逻辑像素）：用 global 坐标会让菜单整体偏移一个窗口位移。
                    _lastTapPosition = down;
                    game.handleTap(down, box.size);
                  },
                  child: RiverpodAwareGameWidget<Duel3DGame>(
                    key: _gameWidgetKey,
                    game: game,
                    // 卡片菜单用 flame overlay 承载：普通 Flutter widget 浮在
                    // 画布之上，不参与 flame 的手势竞技场。
                    overlayBuilderMap: {
                      Duel3DGame.cardMenuOverlay: (context, gameRef) {
                        final game = gameRef as Duel3DGame;
                        return CardMenuOverlay(
                          request: game.cardMenu,
                          onDismiss: game.closeCardMenu,
                          onEntryTap: (entry) => entry.onTap(),
                        );
                      },
                    },
                    // 场景装配完成（Game.load + mount 都跑完）即认为可交接。
                    // 用 loadingBuilder 当探针而不是另加 `onLoad`——flame 的
                    // GameWidget 没有这个回调；loadingBuilder 只在装配中的
                    // 那些帧被调用，装配完就换成正式画面，正好是就绪信号。
                    loadingBuilder: (context) {
                      // 首帧装配期间的占位。这里不能直接 setState：本回调
                      // 运行在 build 内部。交给 `_warming` 队列在帧后置位。
                      _onWarming();
                      return const SizedBox.expand();
                    },
                  ),
                ),
              ),
            ),

          // 赛博 HUD 后处理：只覆盖 3D 场景层，HUD 文字保持清晰。
          // IgnorePointer 内置于 CyberOverlay，不影响射线拾取。
          ValueListenableBuilder<bool>(
            valueListenable: CyberSkin.enabled,
            builder: (context, cyberOn, _) => cyberOn
                ? const Positioned.fill(child: CyberOverlay())
                : const SizedBox.shrink(),
          ),

          // 对象/装备关系投影叠层：目标环、取对象箭头与装备连线。
          Positioned.fill(child: FieldRelationOverlay3D(game: game)),

          // 右上角工具栏（赛博开关 / 阶段操作 / 日志 / 投降）。
          //
          // 其余四块 HUD 主体（双方名牌 / 对方卡背扇形 / 阶段导轨 / 我方
          // 手牌）已全部迁移到 3D（`HandFanComponent` / `PhaseRailComponent`
          // 以及 `Duel3DGame` 自持的两块名牌，世界锚定，平铺在场地旁
          // 相机）。这里只剩需要 Material 点击响应的按钮组，
          // 所以直接挂 `TopBar`，不再经过 `DuelHudLayer`。
          //
          // 定位沿用设计稿 `588:8312`：右缘贴画布 x=1590（不是贴屏幕右缘，
          // 宽屏上多出来的部分留在右侧，工具栏不会飘走），top 14。
          Positioned(
            right: (kHudDesignWidth - 1590) * hudScale,
            top: 14 * hudScale,
            child: ValueListenableBuilder<bool>(
              valueListenable: CyberSkin.enabled,
              builder: (context, cyberOn, _) => TopBar(
                s: hudScale,
                room: room,
                // 是否显示 BO3 比分：观战者不计分，第 1 局（0:0）也不显示。
                showMatchScore:
                    room.selfType.isDuelist && room.matchGamesPlayed > 0,
                actions: [
                  HudAction(
                    icon: cyberOn ? Icons.flash_on : Icons.flash_off,
                    tooltip: cyberOn ? '赛博演出：开（点击关闭）' : '赛博演出：关（点击开启）',
                    color: cyberOn ? CyberPalette.magenta : null,
                    onTap: () => unawaited(CyberSkin.toggle()),
                  ),
                  // 阶段动作（进入战斗阶段 / 结束回合…）挂在 HUD 里：
                  // 设计稿的右侧导轨是**指示器**，不放动作。
                  //
                  // 观战者必须整颗隐藏：`myController` 是座位对齐出来的，
                  // 一旦误判成「轮到我」，点下去就会替决斗者发操作。
                  HudAction(
                    icon: Icons.videocam_outlined,
                    tooltip: '机位：' + _cameraPreset.label + '（点击切换）',
                    onTap: () {
                      final next = _cameraPreset.next;
                      setState(() => _cameraPreset = next);
                      _game?.applyPreset(next);
                    },
                  ),
                  HudAction(
                    icon: Icons.article_outlined,
                    tooltip: '决斗日志',
                    onTap: () => setState(() => _logDrawerOpen = true),
                  ),
                  // 「投降」是决斗者的动作。观战者点了会真的向服务端发
                  // CTOS_SURRENDER，把别人的对局结束掉——必须整颗隐藏。
                  if (isDuelist)
                    HudAction(
                      icon: Icons.flag_outlined,
                      tooltip: '投降',
                      onTap: () => surrenderDialog(context: context, ref: ref),
                    ),
                ],
              ),
            ),
          ),

          // 选择窗口（横幅 + 模态 + 确认）
          const DuelSelectOverlay(),

          // 随机判定揭示（抛硬币/掷骰子/随机选中/猜拳结果，只展示不拦截点击）。
          Consumer(
            builder: (context, ref, _) {
              // 揭示层是纯组件：事件/序号/归属在这里订阅后注入。
              final event = ref.watch(
                randomEventProvider.select((s) => s.event),
              );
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

          // 双方 LP 已由 3D 的两块名牌（`Duel3DGame.oppPlate` / `selfPlate`）呈现
          // （设计稿 F00 的两条 190×34 状态条），Widget 层不再重复画。

          // 上中：match 比分（BO3）。只在决斗者且已打过至少一局时显示；
          // 第 1 局（0:0）画出来只是噪音，还会和回合信息抢视线。
          //
          // 顶边让到对方手牌扇形（3D 的 `handFanOpp`）之下，避免重叠。

          // 右侧阶段导轨已由 3D 的 `PhaseRailComponent` 呈现（设计稿
          // 251..695 的梯形面板）。原来那根 38px 药丸柱在竖屏高度只有
          // 393dp 的手机上会顶出屏幕，已整根去掉；阶段动作改挂右上的
          // 「阶段操作」方块。

          // 左上：连锁徽章。
          //
          // 回合号、阶段、计时已由 [TopBar] 的
          // `TURN 04 / BP / 02:14` 呈现，双方 LP 由 3D 名牌呈现；区域计数条
          // （HAND/DECK/EXTRA/GY/B）按设计稿去掉。这里只保留设计稿没有、
          // 但对局确实需要的连锁徽章。
          //
          // 左边距取 24、顶边取 56（设计 px）：前者与名牌同一条竖线，
          // 后者让开名牌的高度区间（14..46）。
          if (chain.chains.isNotEmpty)
            Positioned(
              left: 24 * hudScale,
              top: 56 * hudScale,
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: 12 * hudScale,
                  vertical: 6 * hudScale,
                ),
                decoration: HudTheme.glowPanel(
                  glow: HudTheme.gold,
                  radius: 16 * hudScale,
                ),
                child: Text(
                  '连锁 ${chain.chains.length}',
                  style: HudTheme.caption.copyWith(
                    fontSize: 11 * hudScale,
                    color: HudTheme.gold,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),

          // 右上按钮组（赛博开关 / 阶段操作 / 日志 / 投降）由页面上方的
          // [TopBar] 统一画成设计稿那排 34×34 方块——位置、描边、
          // 节距都跟 F00 对齐，不再单独摆一排浮动按钮。

          // 左侧卡片详情：贴左缘停靠的抽屉（原来居中，压住半个场地）。
          if (overlay.showInspector && overlay.inspectedCardCode != null)
            Positioned(
              left: 12,
              top: 96,
              bottom: 132,
              child: CardDetailInspector(
                code: overlay.inspectedCardCode,
                info: overlay.inspectedCardInfo,
                onClose: _overlayN.dismissInspector,
              ),
            ),

          // 底部：手牌 + 操作条
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 操作条是交互面（召唤/发动/攻击），不跟 s 收：0.42 倍后
                // 按钮只剩 7dp 高，点不动。它只在有动作时短暂出现。
                // 卡片动作统一走「点卡弹出的官方菜单」，这里不再挂底部
                // 操作条——两套菜单面会让「同一个动作在哪儿点」变得随机。
                // 手牌扇形已由 3D HUD 组件（HandFanComponent）渲染，
                // 这里只留底部让开的间距，避免操作条压在手牌上。
                SizedBox(
                  height:
                      (HandFanProfile.selfBase.boxH -
                          HandFanProfile.selfBase.boxOverhang +
                          29) *
                      hudScale,
                ),
              ],
            ),
          ),

          // 取消按钮。底距按手牌区的设计高（≈170）让开，
          // 同样乘 s——否则收窄手牌后这颗按钮会飘在半场中央。
          if (canCancel)
            Positioned(
              right: 24 * hudScale,
              bottom: 170 * hudScale,
              child: IconButton(
                tooltip: '取消1111',
                onPressed: _cancelOperation,
                iconSize: 18 * hudScale,
                padding: EdgeInsets.zero,
                constraints: BoxConstraints.tight(Size.square(36 * hudScale)),
                style: IconButton.styleFrom(
                  foregroundColor: HudTheme.textPrimary,
                  backgroundColor: HudTheme.panelBg,
                  shape: const CircleBorder(),
                  side: const BorderSide(color: HudTheme.panelBorder),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  minimumSize: Size.square(36 * hudScale),
                ),
                icon: const Icon(Icons.close),
              ),
            ),

          // 等待对手提示（设计稿 688:1）：
          // - 决斗者：紧凑的「等待对方选择」条，只在对方回合显示；
          //   自己的回合里对手响应连锁（currentPlayer 仍是我）不再提示——
          //   MSG_WAITING 已不再处理，这条提示只表达「轮到对方」；
          // - 观战者：没有「我方/对方」立场，沿用中性的 ENG 座位条。
          if (!select.hasActivePrompt &&
              !ref.watch(
                randomEventProvider.select((s) => s.event is RpsChallenge),
              ) &&
              !isMyTurn &&
              !isDuelist)
            Positioned(
              top: (kHudTopRow) * hudScale,
              left: 0,
              right: 0,
              child: Center(
                child: ObserverWaitingChip(
                  label: oppSeatLabel,
                  scale: hudScale,
                ),
              ),
            ),

          // 非阻塞提醒（错过时点 / 连锁无效 / 引擎提示 / 指示物变化）。
          // 有选择窗口/RPS 时让位，避免盖在必答弹窗上。
          if (!select.isWaitingForInput)
            Positioned(
              top: 170 * hudScale,
              left: 0,
              right: 0,
              child: Center(
                child: NoticeToast(
                  scale: hudScale,
                  notice: ref.watch(duelLogProvider.select((s) => s.notice)),
                ),
              ),
            ),

          // 顶部浮动确认卡（A2b）：只读渲染 notifier 计时的当前下标，
          // 己方显示在底部手牌上方、对方显示在顶部（owner 与 myController 比较）。
          Consumer(
            builder: (context, ref, _) {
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
              if (!preview.isFloat) return const SizedBox.shrink();
              return _buildFloatPreview(
                ref,
                owner: preview.owner,
                isExtra: preview.isExtra,
                codes: preview.codes,
                index: preview.index,
                scale: hudScale,
              );
            },
          ),

          // 确认多卡弹窗（A2a）：confirmPanel 非空时模态展示，点击任意处关闭。
          // F18 先后攻提示：房间下发 isFirstTurn 之后居中展示一次
          //（组件自带 2s 停留 + 400ms 淡出，播完在这里摘掉）。
          //
          // `!_bannerPlaying`：开局 isFirstTurn 与第一条 MSG_NEW_PHASE 几乎
          // 同时到达，两张居中的卡会正面叠在一起，所以排队等过场播完。
          if (!_turnHintDismissed &&
              !_bannerPlaying &&
              room.isFirstTurn != null)
            Positioned.fill(
              child: IgnorePointer(
                child: Center(
                  child: TurnOrderHint(
                    isFirst: room.isFirstTurn!,
                    isDuelist: isDuelist,
                    scale: hudScale,
                    onDismiss: () => setState(() => _turnHintDismissed = true),
                  ),
                ),
              ),
            ),

          // F03 阶段过场横幅（L4a）：`_bannerPhase` 只在协议阶段变化时
          // 被赋值，所以这里一挂出来就是一次新的过场；播完自己缩成 0 尺寸。
          if (_bannerPhase != null)
            PhaseBanner(
              // 稳定 key：多卡检查器等浮层插入/移除时，Stack 子节点
              // 按位置对不齐，没有 key 会被当成新元素而重播过场。
              key: const ValueKey('duel_phase_banner'),
              phase: _bannerPhase!,
            ),

          Consumer(
            builder: (context, ref, _) {
              final panel = ref.watch(
                cardConfirmProvider.select((s) => s.confirmPanel),
              );
              if (panel == null) return const SizedBox.shrink();
              // 卡名缓存批次完成时刷新弹窗里的卡名（getCardInfo 惰性加载）。
              ref.watch(duelCardInfoProvider.select((s) => s.version));

              return Positioned.fill(
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: 0.65),
                  child: ConfirmCardsDialog(
                    title: panel.title,
                    codes: panel.codes,
                    cardNameBuilder: (code) =>
                        cardInfoN.getCardInfo(code)?.name ?? 'Card #$code',
                    onDismiss: confirmN.dismissConfirmPanel,
                  ),
                ),
              );
            },
          ),

          // 日志/聊天抽屉
          if (_logDrawerOpen)
            Positioned.fill(
              child: LogDrawer(
                // 战报与聊天各自独立订阅，只在抽屉打开时读快照。
                logs: ref.watch(duelLogProvider.select((s) => s.logs)),
                messages: ref.watch(duelChatProvider).messages,
                onSendChat: (text) => _chatN.sendChat(text),
                onClose: () => setState(() => _logDrawerOpen = false),
              ),
            ),

          // 区域浏览器：右侧停靠的**非模态**面板。不铺遮罩，面板左侧的场地
          // 仍然可点（点别的牌堆直接换内容）。上下让开工具栏与操作条。
          if (overlay.multiCardKey != null)
            Positioned(
              right: 12,
              top: 96,
              bottom: 132,
              // 面板本身是纯组件：区域条目/动作/可发动集合/选中态在这里订阅
              // 后注入，点卡与关闭反过来交回本页执行。
              child: Consumer(
                builder: (context, ref, _) {
                  // 区域浏览器只在 multiCardKey 非空时才有意义；卡片详情
                  // 检查器（showInspector）与它共用一个 InspectorState，
                  // 所以这里必须按 key 判空，不能只看检视层是否打开。
                  final zoneKey = ref.watch(
                    inspectorProvider.select((s) => s.multiCardKey),
                  );
                  if (zoneKey == null) return const SizedBox.shrink();
                  final board = ref.watch(duelBoardProvider);
                  return MultiCardInspector(
                    zoneKey: zoneKey,
                    entries: ref.watch(multiCardEntriesProvider(zoneKey)),
                    actions: ref.watch(multiCardActionsProvider(zoneKey)),
                    activatableSequences: ref.watch(
                      multiCardActivatableSequencesProvider(zoneKey),
                    ),
                    selectedSequence: ref
                        .watch(inspectorProvider)
                        .selectedMultiCardSequence,
                    // 区域记录卡数 vs 可见条目数的差值 = 里侧不可见卡。
                    recordedCount: board.getZoneCodes(zoneKey).length,
                    isDuelist: ref.watch(
                      duelRoomProvider.select((s) => s.selfType.isDuelist),
                    ),
                    onCardTap: _inspectMultiCardEntry,
                    onClose: _overlayN.closeMultiCardInspector,
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
