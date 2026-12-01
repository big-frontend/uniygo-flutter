import 'dart:async';

import 'package:biz/duel/chat/duel_chat_state.dart';
import 'package:biz/duel/field/card_confirm_state.dart';
import 'package:biz/duel/field/duel_field_derived.dart';
import 'package:biz/duel/field/duel_field_state.dart';
import 'package:biz/duel/field/field_overlay_state.dart';
import 'package:biz/duel/field/select_window_state.dart';
import 'package:biz/duel/models/duel_menu.dart';
import 'package:biz/duel/models/select_state.dart';
import 'package:biz/duel/room/duel_room_state.dart';
import 'package:biz/widgets/card_image.dart';
import 'package:duelink/duelink.dart';
import 'package:flame/game.dart' show GameWidget;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'util/duel_3d_bridge.dart';
import 'util/hud_phase_map.dart';
import 'util/hud_scale.dart';
import '../util/duel_room_exit.dart';
import 'widgets/action_bar.dart';
import 'widgets/card_detail_panel.dart';
import 'widgets/confirm_cards_dialog.dart';
import 'widgets/confirm_floating_card.dart';
import 'widgets/cyber_overlay.dart';
import 'widgets/duel_hud_layer.dart';
import 'widgets/duel_overlays.dart';
import 'widgets/hand_bar.dart';
import '../theme/hud_theme.dart';
import 'widgets/phase_banner.dart';
import 'widgets/turn_order_hint.dart';
import 'widgets/zone_count_bar.dart';
import 'duel_3d_game.dart';
import '../theme/cyber_skin.dart';
import 'models/hud_phase.dart';
import 'models/hud_action.dart';

/// 中立座位称谓：观战者没有「我方 / 对方」的立场，改用 ENG-1 / ENG-2
/// 指代引擎玩家编号。
///
/// 观战者视角下 `board.myController` 恒为 1，`selfLp` / `opponentLp`
/// 只是座位对齐的副产品——沿用「我方 / 对方」会把屏幕左侧的玩家
/// 说成「我方」，纯属误导。决斗者仍沿用「我方 / 对方」。
String _seatLabel(int enginePlayer, {required bool isDuelist}) =>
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
  Duel3DBridge? _bridge;
  bool _logDrawerOpen = false;

  /// 当前要播的阶段过场（F03 横幅）。`null` = 还没收到过
  /// `MSG_NEW_PHASE`，此时不挂横幅——否则开局会先闪一张假过场。
  ///
  /// 只在 `board.phase` **变化**时赋值：同阶段的重建不能让横幅重播。
  HudPhase? _bannerPhase;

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

  DuelFieldState get _board => ref.read(duelFieldProvider);
  DuelFieldNotifier get _boardN => ref.read(duelFieldProvider.notifier);
  SelectWindowState get _select => ref.read(selectWindowProvider);
  SelectWindowNotifier get _selectN => ref.read(selectWindowProvider.notifier);
  FieldOverlayState get _overlay => ref.read(fieldOverlayProvider);
  FieldOverlayNotifier get _overlayN => ref.read(fieldOverlayProvider.notifier);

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
    _bridge?.detach();
    super.dispose();
  }

  /// 播一次阶段过场，并在 `PhaseBanner.duration` 内挡住先后攻提示。
  void _playBanner(HudPhase phase) {
    _bannerTimer?.cancel();
    setState(() {
      _bannerPhase = phase;
      _bannerPlaying = true;
    });
    _bannerTimer = Timer(PhaseBanner.duration, () {
      if (!mounted) return;
      setState(() => _bannerPlaying = false);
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
    game.onStandeeTap = _handleStandeeTap;
    _game = game;
    _bridge = Duel3DBridge(game: game)..attach(ref);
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

  /// 立牌点击 → 就地选择优先，否则检视 + 动作条。
  void _handleStandeeTap(String zoneKey) {
    final fieldCard = _board.fieldCards[zoneKey];
    if (fieldCard != null && _selectN.inlineSelectActive) {
      final index = _selectN.inlineOptionIndexForField(fieldCard);
      if (index == null) {
        _inspectCardMut(fieldCard.code);
        return;
      }
      _applyInlineOptionTap(index, fieldCard.code);
      return;
    }
    if (fieldCard == null) return;
    _inspectCardMut(fieldCard.code);
    final actions = resolveFieldActions(fieldCard, _select, _board);
    _overlayN.applyFieldCardSelection(actions.isEmpty ? null : fieldCard);
  }

  /// 地砖点击 → 放置选择 / 区域检视。
  void _handleSlotTap(String slotId) {
    // 放置选择窗口：点击可放置槽位直接回包
    if (_select.placeTargetFieldKeys.contains(slotId)) {
      _selectN.respondSelectPlaceKey(slotId);
      return;
    }
    // 可浏览区域（墓地/额外/除外）
    if (_isBrowsableZone(slotId)) {
      _overlayN.openZoneBrowser(slotId);
    }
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
    if (_selectN.inlineSelectActive) {
      final index = _selectN.inlineOptionIndexForHand(sequence);
      if (index != null) {
        _applyInlineOptionTap(index, code);
        return;
      }
      _inspectCardMut(code);
      return;
    }
    unawaited(_boardN.ensureCardInfo(code));
    _overlayN.applyHandCardTap(sequence, code, _boardN.getCardInfo(code));
  }

  void _applyInlineOptionTap(int index, int code) {
    final select = _select.currentSelect;
    if (select == null) return;
    _inspectCardMut(code);
    switch (select.type) {
      case SelectType.chain:
        _selectN.respondSelectChain(index);
        return;
      case SelectType.unselect:
        _selectN.respondSelectUnselectCard(index);
        return;
      default:
        break;
    }
    if (select.min == 1 && select.max == 1) {
      _selectN.respondInlineMulti([index]);
      return;
    }
    _selectN.toggleInlineOption(index);
  }

  void _inspectCardMut(int code) {
    if (code <= 0) return;
    unawaited(_boardN.ensureCardInfo(code));
    _overlayN.applyInspect(code, _boardN.getCardInfo(code));
  }

  void _cancelOperation() {
    if (_select.inlineSelectedCount > 0) {
      _selectN.clearInlineSelection();
      return;
    }
    _overlayN.clearLocalUi();
    if (_overlay.showInspector) _overlayN.dismissInspector();
  }

  /// 阶段操作菜单（原来挂在右侧药丸导轨底部的闪电按钮上）。
  ///
  /// 现在入口是 HUD 右上的「阶段操作」方块，样式沿用原来的底部弹层。
  void _showPhaseActions(BuildContext context, List<ActionMenuEntry> entries) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SafeArea(
        child: Container(
          margin: const EdgeInsets.all(16),
          decoration: HudTheme.glowPanel(),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text('阶段操作', style: HudTheme.title),
              ),
              for (final entry in entries)
                ListTile(
                  title: Text(entry.label, style: HudTheme.body),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    entry.onTap();
                  },
                ),
            ],
          ),
        ),
      ),
    );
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
    final myController = ref.read(duelFieldProvider).myController;
    final isSelf = owner == myController;
    final boardN = ref.read(duelFieldProvider.notifier);
    final confirmN = ref.read(cardConfirmProvider.notifier);
    return Positioned(
      top: isSelf ? null : 120 * scale,
      bottom: isSelf ? 180 * scale : null,
      right: 150 * scale,
      child: ConfirmFloatingCard(
        codes: codes,
        currentIndex: index,
        title: isExtra ? '额外卡组顶部' : '卡组顶部',
        cardNameBuilder: (code) =>
            boardN.getCardInfo(code)?.name ?? 'Card #$code',
        onDismiss: confirmN.dismissConfirmPanel,
      ),
    );
  }

  // ───────────────────────── 构建 ─────────────────────────

  @override
  Widget build(BuildContext context) {
    _ensureGame();
    final game = _gameOrThrow;
    final board = ref.watch(duelFieldProvider);
    final overlay = ref.watch(fieldOverlayProvider);
    final select = ref.watch(selectWindowProvider);
    final fieldActions = ref.watch(fieldActionMenuProvider);
    final handActions = ref.watch(handActionMenuProvider);
    final phaseActions = ref.watch(phaseActionMenuProvider);
    // match 比分：房间状态累计的跨局战绩。观战者不计分，第 1 局（0:0）也不显示。
    final room = ref.watch(duelRoomProvider);
    // 观战者没有立场：比分不显示，「我方 / 对方」也要换成中性称谓。
    final isDuelist = room.selfType.isDuelist;
    // 「比分是否显示」和「别的浮层要不要让位」必须同源，见 hud_scale.dart。
    final showMatchScore = hudShowsMatchScore(room);

    final isMyTurn = board.currentPlayer == board.myController;
    // 观战者的 isMyTurn 没有「轮到我」的含义，只表示「当前行动方是否
    // 那个座位对齐出来的 myController」；提示语必须中性化。
    final mySeatLabel = _seatLabel(board.myController, isDuelist: isDuelist);
    final oppSeatLabel = _seatLabel(
      1 - board.myController,
      isDuelist: isDuelist,
    );
    final selectN = ref.read(selectWindowProvider.notifier);
    final selfName = board.playerNameOf(board.myController);
    final oppName = board.playerNameOf(1 - board.myController);
    final canCancel =
        overlay.hasAnyOverlayOpen ||
        overlay.showInspector ||
        select.inlineSelectedCount > 0;

    // 阶段过场：只在协议阶段真正变化时重播。`idle` 是「还没开打」，
    // 映射出来的抽卡阶段不播，避免开局先闪一张假过场。
    // 放在 build 里的 ref.listen 只注册一次，不会因重建重复订阅。
    ref.listen<DuelFieldState>(duelFieldProvider, (prev, next) {
      if (prev == null || prev.phase == next.phase) return;
      if (next.phase == DuelPhase.idle) return;
      _playBanner(hudPhaseOf(next.phase));
    });

    final hudPhase = hudPhaseOf(board.phase);
    final hudTimer = formatDuelTimer(
      isMyTurn ? board.selfTimeLeft : board.opponentTimeLeft,
    );
    // HUD 缩放基准：`s = 屏高 / 900`，与 [DuelHudLayer]、[PhaseBanner] 同一条。
    //
    // 页面上所有**常驻浮层**（手牌扇形、区域计数条、连锁徽章、比分、等待
    // 提示、取消按钮、先后攻提示、浮动确认卡的偏移）都乘它，别写死像素——
    // 设计稿是 1600×900 一张画布，手机上高度只有 ~377dp，s≈0.42；混进一套
    // 未缩放的元素就会明显比 HUD 大一圈（实机上柜台计数条曾比名牌大 2.4 倍）。
    //
    // 例外（刻意不缩）：**阅读 / 交互面**——操作条 ActionBar、卡片详情
    // CardDetailPanel、浮动确认卡本体、区域浏览器、各类弹窗。它们要看清牌面、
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
              child: GestureDetector(
                key: _gameAreaKey,
                behavior: HitTestBehavior.opaque,
                onTapUp: (details) {
                  final box =
                      _gameAreaKey.currentContext?.findRenderObject()
                          as RenderBox?;
                  if (box == null) return;
                  game.handleTap(details.localPosition, box.size);
                },
                child: GameWidget(
                  game: game,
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

          // 赛博 HUD 后处理：只覆盖 3D 场景层，HUD 文字保持清晰。
          // IgnorePointer 内置于 CyberOverlay，不影响射线拾取。
          ValueListenableBuilder<bool>(
            valueListenable: CyberSkin.enabled,
            builder: (context, cyberOn, _) => cyberOn
                ? const Positioned.fill(child: CyberOverlay())
                : const SizedBox.shrink(),
          ),

          // F00 设计稿 HUD 层：氛围辉光 + 双方名牌 + 顶部对方卡背扇形 +
          // 右侧阶段导轨 + 右上 TURN 栏。整层是 IgnorePointer，只在右上
          // 那排方块里放真正的按钮（赛博开关 / 阶段操作 / 日志 / 投降）。
          //
          // 底部手牌扇形由本页自己的 `HandBar` 画（要可点、带选中态），
          // 因此只关掉这一块，避免两套手牌叠在一起。
          Positioned.fill(
            child: ValueListenableBuilder<bool>(
              valueListenable: CyberSkin.enabled,
              builder: (context, cyberOn, _) => DuelHudLayer(
                playerName: oppName,
                lp: board.opponentLp,
                hand: board.opponentHand.length,
                deck: board.oppDeck,
                turn: board.turnCount,
                // 当前行动方是谁的回合：`isMyTurn` 为真时就是「我方/本座位」。
                turnSide: isMyTurn ? '$mySeatLabel回合' : '$oppSeatLabel回合',
                phase: hudPhase,
                timer: hudTimer,
                opponentHand: board.opponentHand.length,
                selfName: selfName,
                selfLp: board.selfLp,
                selfHand: board.selfHand.length,
                selfDeck: board.selfDeck,
                showSelfHand: false,
                topRightActions: [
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
                  if (isDuelist && phaseActions.isNotEmpty)
                    HudAction(
                      icon: Icons.skip_next_outlined,
                      tooltip: '阶段操作',
                      color: HudTheme.cyan,
                      onTap: () => _showPhaseActions(context, phaseActions),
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

          // 双方 LP / HAND / DECK 已由 [DuelHudLayer] 的上下名牌呈现
          // （设计稿 F00 就是这两条 300×32 的状态条），不再单独挂 LpBar。

          // 上中：match 比分（BO3）。只在决斗者且已打过至少一局时显示；
          // 第 1 局（0:0）画出来只是噪音，还会和回合信息抢视线。
          //
          // 顶边让到对方卡背扇形（`top: 12`、高 90 设计 px）之下：扇形是
          // 本轮 HUD 层新挂的，原来 `top: 12` 会和它正面重叠。
          if (showMatchScore)
            Positioned(
              top: kHudTopRow * hudScale,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Center(
                  child: _MatchScoreBadge(room: room, scale: hudScale),
                ),
              ),
            ),

          // 右侧阶段导轨已由 [DuelHudLayer] 的 F00 梯形导轨呈现（按设计稿
          // 251..695 缩放）。原来那根 38px 药丸柱在竖屏高度只有 393dp 的
          // 手机上会顶出屏幕（DP 整格看不见），已整根去掉；阶段动作改挂
          // HUD 右上的「阶段操作」方块。

          // 左上：连锁 / 区域计数。
          //
          // 回合号、阶段、计时与双方 LP 已由 [DuelHudLayer] 的
          // `TURN 04 / BP / 02:14` 与两条名牌呈现，这里只保留设计稿
          // 没有、但对局确实需要的两块：连锁数与区域入口。
          //
          // 左边距取 24、顶边取 56（设计 px）：前者与名牌同一条竖线，
          // 后者让开名牌的高度区间（14..46）。
          Positioned(
            left: 24 * hudScale,
            top: 56 * hudScale,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (board.chains.isNotEmpty)
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: 12 * hudScale,
                      vertical: 6 * hudScale,
                    ),
                    decoration: HudTheme.glowPanel(
                      glow: HudTheme.gold,
                      radius: 16 * hudScale,
                    ),
                    child: Text(
                      '连锁 ${board.chains.length}',
                      style: HudTheme.caption.copyWith(
                        fontSize: 11 * hudScale,
                        color: HudTheme.gold,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                // 对方区域计数条（B2）：挂在左上信息簇下方，与连锁徽章对齐。
                Padding(
                  padding: EdgeInsets.only(
                    top: board.chains.isEmpty ? 0 : 6 * hudScale,
                  ),
                  child: ZoneCountBar(
                    handCount: board.opponentHand.length,
                    deckCount: board.oppDeck,
                    extraCount: board.oppExtra,
                    graveCount: board.oppGrave,
                    removedCount: board.oppRemoved,
                    scale: hudScale,
                    onExtraTap: () => _overlayN.openZoneBrowser('opp_extra'),
                    onGraveTap: () => _overlayN.openZoneBrowser('opp_grave'),
                    onRemovedTap: () =>
                        _overlayN.openZoneBrowser('opp_removed'),
                  ),
                ),
              ],
            ),
          ),

          // 右上按钮组（赛博开关 / 日志 / 投降）已注入 [DuelHudLayer] 的
          // `topRightActions`，由 HUD 层统一画成设计稿那排 31×31 方块——
          // 位置、描边、节距都跟 F00 对齐，不再单独摆一排浮动按钮。

          // 左侧卡片详情
          if (overlay.showInspector && overlay.inspectedCardCode != null)
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: Center(
                child: CardDetailPanel(
                  code: overlay.inspectedCardCode,
                  info: overlay.inspectedCardInfo,
                  onClose: _overlayN.dismissInspector,
                ),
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
                // 己方区域计数条（B2）：置于手牌条/操作条上方，随底部堆叠自然上移，
                // 避免与居中的操作条重叠（用 Positioned 固定底边会互相遮挡）。
                Padding(
                  padding: EdgeInsets.only(bottom: 6 * hudScale),
                  child: Center(
                    child: ZoneCountBar(
                      handCount: board.selfHand.length,
                      deckCount: board.selfDeck,
                      extraCount: board.selfExtra,
                      graveCount: board.selfGrave,
                      removedCount: board.selfRemoved,
                      scale: hudScale,
                      onExtraTap: () => _overlayN.openZoneBrowser('self_extra'),
                      onGraveTap: () => _overlayN.openZoneBrowser('self_grave'),
                      onRemovedTap: () =>
                          _overlayN.openZoneBrowser('self_removed'),
                    ),
                  ),
                ),
                // 操作条是交互面（召唤/发动/攻击），不跟 s 收：0.42 倍后
                // 按钮只剩 7dp 高，点不动。它只在有动作时短暂出现。
                if (fieldActions.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: ActionBar(
                      entries: fieldActions,
                      onClose: _cancelOperation,
                    ),
                  )
                else if (handActions.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: ActionBar(
                      entries: handActions,
                      onClose: _cancelOperation,
                    ),
                  ),
                // 底边按设计稿手牌扇形的下边距（29 设计 px）让开：
                // 空手牌时计数条不会贴着屏幕底边。
                Padding(
                  padding: EdgeInsets.only(bottom: 29 * hudScale),
                  child: HandBar(
                    cards: board.selfHand,
                    selectedSequence: overlay.selectedHandSequence,
                    selectableSequences: selectN.inlineSelectableHandSequences,
                    checkedSequences: selectN.inlineSelectedHandSequences,
                    scale: hudScale,
                    onCardTap: _handleHandCardTap,
                  ),
                ),
              ],
            ),
          ),

          // 取消按钮。底距按「手牌扇形 + 区域计数条」的设计高（≈170）让开，
          // 同样乘 s——否则收窄手牌后这颗按钮会飘在半场中央。
          if (canCancel)
            Positioned(
              right: 24 * hudScale,
              bottom: 170 * hudScale,
              child: _HudIconButton(
                icon: Icons.close,
                tooltip: '取消',
                scale: hudScale,
                onTap: _cancelOperation,
              ),
            ),

          // 等待提示。同样要躲开对方卡背扇形：扇形占到 102 设计 px，
          // 比分徽章若也在，就把这行再往下推一格，两者不叠。
          if (!isMyTurn && !select.isWaitingForInput)
            Positioned(
              top: hudTopRowOf(room) * hudScale,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: 14 * hudScale,
                    vertical: 6 * hudScale,
                  ),
                  decoration: HudTheme.panel(radius: 16 * hudScale),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 12 * hudScale,
                        height: 12 * hudScale,
                        child: CircularProgressIndicator(
                          strokeWidth: (2 * hudScale).clamp(0.8, 2.0),
                          color: HudTheme.cyan,
                        ),
                      ),
                      SizedBox(width: 8 * hudScale),
                      // 观战者不是「在等对方」，只是在旁观当前行动方。
                      Text(
                        '$oppSeatLabel 行动中…',
                        style: HudTheme.caption.copyWith(
                          fontSize: 11 * hudScale,
                        ),
                      ),
                    ],
                  ),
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
          if (_bannerPhase != null) PhaseBanner(phase: _bannerPhase!),

          Consumer(
            builder: (context, ref, _) {
              final panel = ref.watch(
                cardConfirmProvider.select((s) => s.confirmPanel),
              );
              if (panel == null) return const SizedBox.shrink();
              // 卡名缓存批次完成时刷新弹窗里的卡名（getCardInfo 惰性加载）。
              ref.watch(duelFieldProvider.select((s) => s.cardInfoVersion));
              final confirmN = ref.read(cardConfirmProvider.notifier);
              final boardN = ref.read(duelFieldProvider.notifier);
              return Positioned.fill(
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: 0.65),
                  child: ConfirmCardsDialog(
                    title: panel.title,
                    codes: panel.codes,
                    cardNameBuilder: (code) =>
                        boardN.getCardInfo(code)?.name ?? 'Card #$code',
                    onDismiss: confirmN.dismissConfirmPanel,
                  ),
                ),
              );
            },
          ),

          // 日志/聊天抽屉
          if (_logDrawerOpen)
            Positioned.fill(
              child: _LogDrawer(
                onClose: () => setState(() => _logDrawerOpen = false),
              ),
            ),

          // 区域浏览器
          if (overlay.openZoneBrowserKey != null)
            Positioned.fill(
              child: _ZoneBrowser(zoneKey: overlay.openZoneBrowserKey!),
            ),
        ],
      ),
    );
  }
}

/// 场地页顶部的 match 比分徽标：`1 : 0` + 局号。
///
/// 刻意做得小且半透明：场地页的信息主体是牌面与 LP，比分只是「这场打到
/// 第几局、谁领先」的参考。领先方用金色，落后方用次级灰。
class _MatchScoreBadge extends StatelessWidget {
  const _MatchScoreBadge({required this.room, required this.scale});

  final DuelRoomState room;

  /// `s = 屏高 / 900`：比分徽章的尺寸/字号全部按设计 px 给，乘它落屏。
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final myLead = room.myMatchWins > room.opponentMatchWins;
    final oppLead = room.opponentMatchWins > room.myMatchWins;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 14 * s, vertical: 5 * s),
      decoration: HudTheme.panel(radius: 16 * s),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${room.myMatchWins}',
            style: TextStyle(
              color: myLead ? HudTheme.gold : HudTheme.textSecondary,
              fontSize: 15 * s,
              fontWeight: FontWeight.w800,
              fontFamily: 'JetBrains Mono',
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 8 * s),
            child: Text(
              ':',
              style: HudTheme.caption.copyWith(
                fontSize: 11 * s,
                color: HudTheme.textSecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Text(
            '${room.opponentMatchWins}',
            style: TextStyle(
              color: oppLead ? HudTheme.gold : HudTheme.textSecondary,
              fontSize: 15 * s,
              fontWeight: FontWeight.w800,
              fontFamily: 'JetBrains Mono',
            ),
          ),
          SizedBox(width: 10 * s),
          Container(
            width: (1 * s).clamp(0.5, 1.0),
            height: 12 * s,
            color: HudTheme.panelBorder,
          ),
          SizedBox(width: 10 * s),
          Text(
            '第 ${room.matchGameNumber} 局',
            style: HudTheme.caption.copyWith(
              fontSize: 11 * s,
              color: HudTheme.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _HudIconButton extends StatelessWidget {
  const _HudIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    required this.scale,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  /// `s = 屏高 / 900`。设计稿没有这颗按钮（取消是功能口），
  /// 尺寸沿用 HUD 方块的量级：36 设计 px 圆钮。
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18 * s),
        child: Container(
          width: 36 * s,
          height: 36 * s,
          alignment: Alignment.center,
          decoration: HudTheme.panel(radius: 18 * s),
          child: Icon(icon, color: HudTheme.textPrimary, size: 18 * s),
        ),
      ),
    );
  }
}

/// 决斗日志 + 聊天抽屉（右侧滑入）。
class _LogDrawer extends ConsumerStatefulWidget {
  const _LogDrawer({required this.onClose});

  final VoidCallback onClose;

  @override
  ConsumerState<_LogDrawer> createState() => _LogDrawerState();
}

class _LogDrawerState extends ConsumerState<_LogDrawer> {
  final _input = TextEditingController();

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final logs = ref.watch(duelFieldProvider).duelLogs;
    final chat = ref.watch(duelChatProvider).messages;
    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            onTap: widget.onClose,
            child: const ColoredBox(color: Color(0x66000000)),
          ),
        ),
        Container(
          width: 320,
          color: HudTheme.bgDeep,
          padding: const EdgeInsets.all(12),
          child: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text('决斗日志', style: HudTheme.title),
                    const Spacer(),
                    InkWell(
                      onTap: widget.onClose,
                      child: const Icon(
                        Icons.close,
                        color: HudTheme.textSecondary,
                        size: 18,
                      ),
                    ),
                  ],
                ),
                const Divider(color: HudTheme.panelBorder),
                Expanded(
                  child: ListView(
                    reverse: true,
                    children: [
                      for (final log in logs.reversed)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Text(log, style: HudTheme.caption),
                        ),
                      if (chat.isNotEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 6),
                          child: Text('—— 聊天 ——', style: HudTheme.caption),
                        ),
                      for (final msg in chat.reversed)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Text(
                            '${msg.name}: ${msg.message}',
                            style: HudTheme.caption.copyWith(
                              color: HudTheme.cyan,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _input,
                        style: HudTheme.body,
                        decoration: const InputDecoration(
                          hintText: '发送聊天…',
                          hintStyle: HudTheme.caption,
                          isDense: true,
                          enabledBorder: UnderlineInputBorder(
                            borderSide: BorderSide(color: HudTheme.panelBorder),
                          ),
                        ),
                        onSubmitted: _send,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.send, size: 18),
                      color: HudTheme.cyan,
                      onPressed: () => _send(_input.text),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _send(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    ref.read(duelChatProvider.notifier).sendChat(trimmed);
    _input.clear();
  }
}

/// 区域浏览器（墓地/额外/除外）底部弹层。
///
/// 数据与动作全部走 biz derived provider（对照 room2 zone_browser_modal
/// 的接线）：zoneBrowserEntriesProvider 在选择窗口激活时会把可发动的
/// 区域内卡合并进列表，zoneBrowserActionsProvider 把「发动/特殊召唤」
/// 等动作译成选择窗口应答——旧实现纯检视，墓地诱发发动类操作在 3D 房
/// 无法完成（死锁）。
class _ZoneBrowser extends ConsumerWidget {
  const _ZoneBrowser({required this.zoneKey});

  final String zoneKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(zoneBrowserEntriesProvider(zoneKey));
    final overlay = ref.watch(fieldOverlayProvider);
    final actions = ref.watch(zoneBrowserActionsProvider(zoneKey));
    final activatable = ref.watch(
      zoneBrowserActivatableSequencesProvider(zoneKey),
    );
    final overlayN = ref.read(fieldOverlayProvider.notifier);
    final boardN = ref.read(duelFieldProvider.notifier);
    // 观战者没有「己方 / 对方」，用引擎编号代替。
    final isDuelist = ref.watch(
      duelRoomProvider.select((s) => s.selfType.isDuelist),
    );
    final title = switch (zoneKey) {
      'self_grave' => '${_seatLabel(0, isDuelist: isDuelist)}墓地',
      'opp_grave' => '${_seatLabel(1, isDuelist: isDuelist)}墓地',
      'self_removed' => '${_seatLabel(0, isDuelist: isDuelist)}除外',
      'opp_removed' => '${_seatLabel(1, isDuelist: isDuelist)}除外',
      'self_extra' => '${_seatLabel(0, isDuelist: isDuelist)}额外卡组',
      'opp_extra' => '${_seatLabel(1, isDuelist: isDuelist)}额外卡组',
      _ => zoneKey,
    };
    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            onTap: overlayN.closeZoneBrowser,
            child: const ColoredBox(color: Color(0x66000000)),
          ),
        ),
        Expanded(
          child: Container(
            color: HudTheme.bgDeep,
            padding: const EdgeInsets.all(16),
            child: SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text('$title（${entries.length}）', style: HudTheme.title),
                      const Spacer(),
                      InkWell(
                        onTap: overlayN.closeZoneBrowser,
                        child: const Icon(
                          Icons.close,
                          color: HudTheme.textSecondary,
                          size: 18,
                        ),
                      ),
                    ],
                  ),
                  const Divider(color: HudTheme.panelBorder),
                  Expanded(
                    child: entries.isEmpty
                        ? const Center(
                            child: Text('（空）', style: HudTheme.caption),
                          )
                        : GridView.builder(
                            gridDelegate:
                                const SliverGridDelegateWithMaxCrossAxisExtent(
                                  maxCrossAxisExtent: 82,
                                  childAspectRatio: 59 / 86,
                                  mainAxisSpacing: 8,
                                  crossAxisSpacing: 8,
                                ),
                            itemCount: entries.length,
                            itemBuilder: (context, index) {
                              final entry = entries[index];
                              final selected =
                                  overlay.selectedZoneBrowserSequence ==
                                  entry.sequence;
                              // 当前窗口下可发动/可召唤的卡：右上角
                              // 「可发动」角标（与选中描边区分）。
                              final canActivate = activatable.contains(
                                entry.sequence,
                              );
                              return GestureDetector(
                                onTap: () {
                                  final code = entry.code;
                                  unawaited(boardN.ensureCardInfo(code));
                                  // 点卡 = 选中（驱动动作菜单）+ 检视；
                                  // 可执行动作经下方动作栏回包应答。
                                  overlayN.applyZoneBrowserCardInspect(
                                    entry.sequence,
                                    code,
                                    boardN.getCardInfo(code),
                                  );
                                },
                                child: Container(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(4),
                                    border: selected
                                        ? Border.all(
                                            color: HudTheme.cyan,
                                            width: 2,
                                          )
                                        : null,
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        CardImage(
                                          code: entry.code,
                                          width: 82,
                                          height: 120,
                                        ),
                                        if (canActivate)
                                          Positioned(
                                            left: 2,
                                            top: 2,
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 3,
                                                    vertical: 1,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: HudTheme.cyan,
                                                borderRadius:
                                                    BorderRadius.circular(3),
                                              ),
                                              child: const Text(
                                                '可发动',
                                                style: TextStyle(
                                                  color: Colors.black,
                                                  fontSize: 7,
                                                  fontWeight: FontWeight.w900,
                                                  height: 1.2,
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                  // 可执行动作（发动/特殊召唤等，biz 已译成选择窗口应答）
                  if (actions.isNotEmpty) ...[
                    const Divider(color: HudTheme.panelBorder),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final action in actions)
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: HudTheme.cyanDim,
                            ),
                            onPressed: action.onTap,
                            child: Text(action.label),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
