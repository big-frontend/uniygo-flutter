import 'dart:math' as math;
import 'widgets/screen_hands.dart';
import 'package:biz/duel/states/select_state.dart';
import 'package:biz/duel/field/action_menu_provider.dart';
import 'dart:async';

import 'package:biz/duel/chat/duel_chat_provider.dart';
import 'package:biz/duel/field/card_confirm_provider.dart';
import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/duel/field/duel_card_info_provider.dart';
import 'package:biz/duel/field/duel_log_provider.dart';
import 'package:biz/duel/field/duel_status_provider.dart';
import 'package:biz/duel/field/inspector_provider.dart';
import 'package:biz/duel/field/random_event_provider.dart';
import 'package:biz/duel/field/select_provider.dart';
import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/duel/states/action_menu_state.dart';
import 'package:biz/route.dart';
import 'package:biz/service_providers.dart';
import 'package:biz/widgets/card_detail_inspector.dart';
import 'package:biz/widgets/notice_toast.dart';
import 'package:biz/widgets/random_event_overlay.dart';
import 'package:duel_room3/field/util/hud.dart';
import 'package:duel_room3/field/widgets/inspector/multi_card_inspector.dart';
import 'package:duelink/duelink.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show BrowserContextMenu;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../theme/cyber_skin.dart';
import '../theme/hud_theme.dart';
import '../util/duel_room_exit.dart';
import '../widgets/duel_backdrop.dart' show DuelViewport;
import '../widgets/room_layout.dart';
import 'duel_3d_game.dart';
import 'duel_select_overlay.dart';
import 'field_interaction.dart';
import 'models/camera_shot.dart';
import 'models/duel_stage.dart';
import 'models/field_layout.dart';
import 'models/table_projection.dart';
import 'widgets/arena_backdrop.dart';
import 'widgets/confirm/confirm_cards_dialog.dart';
import 'widgets/confirm/confirm_floating_card.dart';
import 'widgets/cyber_overlay.dart';
import 'widgets/field_chrome.dart';
import 'widgets/field_drawer.dart';
import 'widgets/field_scene.dart';
import 'widgets/phase_banner.dart';
import 'widgets/turn_order_hint.dart';

/// 中立座位称谓：观战者没有「我方 / 对方」的立场，改用 ENG-1 / ENG-2
/// 指代引擎玩家编号。
///
/// 观战者视角下 `board.myController` 恒为 1，`selfLp` / `opponentLp`
/// 只是座位对齐的副产品——沿用「我方 / 对方」会把屏幕左侧的玩家
/// 说成「我方」，纯属误导。决斗者仍沿用「我方 / 对方」。
String seatLabel(int enginePlayer, {required bool isDuelist}) =>
    isDuelist ? (enginePlayer == 0 ? '我方' : '对方') : 'ENG-${enginePlayer + 1}';

/// 布局断点只移动场地视口和 HUD，不重建游戏或连接。
class DuelFieldPage3D extends ConsumerStatefulWidget {
  const DuelFieldPage3D({
    super.key,
    required this.players,
    this.onSceneReady,
    this.initializeGpu = Duel3DGame.ensureGpuBackend,
  });

  /// 创建游戏前初始化 GPU。
  final Future<void> Function() initializeGpu;
  final List<PlayerInfo> players;
  final VoidCallback? onSceneReady;
  @override
  ConsumerState<DuelFieldPage3D> createState() => _DuelFieldPage3DState();
}

class _DuelFieldPage3DState extends ConsumerState<DuelFieldPage3D> {
  late final FieldInteraction _input = FieldInteraction(ref);
  final _draft = TextEditingController();
  Duel3DGame? _game;
  bool _loadFailed = false;
  int _attempt = 0;
  bool _turnHintDismissed = false;
  bool _turnHintPlayed = false;

  void _playTurnHint() {
    if (_turnHintPlayed) return;
    _turnHintPlayed = true;
    unawaited(ref.read(ygoSoundServiceProvider).playTurnHint());
  }

  DuelPhase? _banner;
  Timer? _bannerTimer;

  // Web 只在鼠标位于牌桌上时接管右键。串行处理跨帧进出，离房恢复原设置。
  Future<void> _menuChange = Future.value();
  bool _ownsContextMenu = false;
  void _hoverTable(bool inside) {
    if (!kIsWeb) return;
    _menuChange = _menuChange.then((_) async {
      if (inside && mounted && BrowserContextMenu.enabled) {
        await BrowserContextMenu.disableContextMenu();
        _ownsContextMenu = true;
      } else if (!inside && _ownsContextMenu) {
        await BrowserContextMenu.enableContextMenu();
        _ownsContextMenu = false;
      }
    });
  }

  @override
  void initState() {
    super.initState();
    unawaited(CyberSkin.restore());
    unawaited(_startScene());
  }

  Future<void> _startScene() async {
    final attempt = ++_attempt;
    if (_loadFailed) setState(() => _loadFailed = false);
    try {
      await widget.initializeGpu();
      if (!mounted || attempt != _attempt) return;
      final game = Duel3DGame(
        screenHud: true,
        myController: ref.read(duelBoardProvider).myController,
      );
      setState(() => _game = game);
      await game.sceneReady;
      if (mounted && game == _game) widget.onSceneReady?.call();
    } catch (error) {
      if (attempt == _attempt) _failScene(error);
    }
  }

  void _failScene(Object error) {
    if (!mounted || _loadFailed) return;
    debugPrint('3D 场地加载失败：$error');
    _game?.detachPlayback();
    setState(() {
      _game = null;
      _loadFailed = true;
    });
  }

  @override
  void dispose() {
    _bannerTimer?.cancel();
    _hoverTable(false);
    _game?.detachPlayback();
    _input.dispose();
    _draft.dispose();
    super.dispose();
  }

  void _exit() => backHomeDialog(
    context: context,
    ref: ref,
    title: '退出房间',
    content: '是否确认退出当前房间？',
  );

  void _tool(RoomTool tool) {
    if (!mounted || _input.blocked) return;
    switch (tool) {
      case RoomTool.effects:
        unawaited(CyberSkin.toggle());
      case RoomTool.settings:
        context.push(Routes.settings);
      case RoomTool.camera:
        final game = _game;
        if (game != null && game.isSceneReady) {
          setState(() => game.applyPreset(game.currentPreset.next));
        }
      case RoomTool.surrender:
        if (ref.read(duelRoomProvider).selfType.isDuelist) {
          surrenderDialog(context: context, ref: ref);
        }
      case RoomTool.exit:
        _exit();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loadFailed) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _exit();
        },
        child: ColoredBox(
          color: const Color(0xff080f1f),
          child: SizedBox.expand(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.error_outline,
                      size: 40,
                      color: HudTheme.cyan,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      '3D 场地加载失败',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      '请检查设备或浏览器是否支持 GPU 渲染。',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: 20),
                    Wrap(
                      spacing: 16,
                      alignment: WrapAlignment.center,
                      children: [
                        OutlinedButton(
                          onPressed: _exit,
                          child: const Text('退出房间'),
                        ),
                        FilledButton(
                          onPressed: _startScene,
                          child: const Text('重试'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    ref.listen(inspectorProvider.select((s) => s.multiCardKey), (
      before,
      after,
    ) {
      final sound = ref.read(ygoSoundServiceProvider);
      unawaited(after == null ? sound.playZoneClose() : sound.playZoneOpen());
    });
    ref.listen(duelChatProvider.select((s) => s.messages), (before, after) {
      if (after.isNotEmpty && before?.lastOrNull != after.last) {
        _input.messageArrived();
      }
    });
    ref.listen(
      selectProvider.select((s) => s.generation),
      (_, _) => _input.promptChanged(),
    );
    ref.listen(duelStatusProvider.select((s) => s.phase), (prev, next) {
      if (prev == null ||
          prev == next ||
          next == DuelPhase.idle ||
          MediaQuery.disableAnimationsOf(context)) {
        return;
      }
      _bannerTimer?.cancel();
      setState(() {
        if (_turnHintPlayed) _turnHintDismissed = true;
        _banner = next;
      });
      _bannerTimer = Timer(PhaseBanner.duration, () {
        if (mounted) setState(() => _banner = null);
      });
    });
    final duelist = ref.watch(
      duelRoomProvider.select((s) => s.selfType.isDuelist),
    );
    ref.listen(duelBoardProvider.select((s) => s.myController), (
      before,
      after,
    ) {
      if (_game != null && _game!.myController != after) {
        _game?.detachPlayback();
        setState(() => _game = null);
        unawaited(_startScene());
      }
    });
    final hud = ref.watch(duelStatusProvider);
    final mine =
        hud.currentPlayer ==
        ref.watch(duelBoardProvider.select((s) => s.myController));
    final game = _game;
    if (game != null) {
      game.setTimer(
        formatDuelTimer(mine ? hud.selfTimeLeft : hud.opponentTimeLeft),
        mine: mine,
      );
    }
    ref.listen(actionMenuProvider, (_, next) {
      if (next != null) _game?.clearHover();
    });
    final owner = ref.watch(actionMenuProvider);
    final handCount = owner is HandMenu
        ? ref.watch(duelBoardProvider.select((board) => board.selfHand.length))
        : 0;
    final inspect = ref.watch(inspectorProvider);
    final zone = inspect.multiCardKey;
    final code = inspect.showInspector ? inspect.inspectedCardCode : null;
    final scale = DuelStage.resolve(MediaQuery.sizeOf(context)).panelScale;
    final feedback = _feedback(duelist, scale);
    final banner = _banner;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_input.handleBack()) _exit();
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          const ArenaBackdrop(),
          DuelViewport(
            child: ListenableBuilder(
              listenable: Listenable.merge([_input, CyberSkin.enabled]),
              builder: (context, _) => LayoutBuilder(
                builder: (context, box) {
                  if (box.biggest.isEmpty) return const SizedBox.shrink();
                  final base = DuelStage.resolve(box.biggest);
                  final panel = _input.panel(base.autoLog);
                  final showDrawer = zone == null && panel != FieldPanel.closed;
                  final stage = showDrawer || zone != null
                      ? DuelStage.resolve(box.biggest, panelOpen: true)
                      : base;
                  final keyboard = panel == FieldPanel.chat
                      ? MediaQuery.viewInsetsOf(context).bottom
                      : 0.0;
                  var commandRect = stage.commands;
                  Rect? cardRect;
                  if (owner is HandMenu && owner.sequence < handCount) {
                    cardRect = ScreenHands.cardRect(
                      stage.size,
                      handCount,
                      owner.sequence,
                      raised: true,
                    ).shift(-stage.world.topLeft);
                  } else if (owner is FieldMenu) {
                    if (game != null && game.isSceneReady) {
                      cardRect = game.fieldCardScreenRect(
                        owner.card.zoneKey,
                        stage.world.size,
                      );
                    }
                    if (cardRect == null) {
                      final board = ref.read(duelBoardProvider);
                      final slot = Field3DLayout.buildSlots(board.myController)
                          .where((s) => s.slotKeys.contains(owner.card.zoneKey))
                          .firstOrNull;
                      if (slot != null) {
                        final local = MatrixUtils.transformPoint(
                          TableProjection.plane(stage.world.size, 0),
                          Offset(slot.center.x, slot.center.z) *
                              TableProjection.unit,
                        );
                        cardRect = Rect.fromCenter(
                          center: stage.world.size.center(Offset.zero) + local,
                          width: 50,
                          height: 60,
                        );
                      }
                    }
                  }
                  if (cardRect != null) {
                    final anchor = cardRect.shift(stage.world.topLeft);
                    final w = 260 * stage.controlScale;
                    final h = 78 * stage.controlScale;
                    commandRect = Rect.fromLTWH(
                      (anchor.center.dx - w / 2).clamp(
                        0.0,
                        stage.size.width - w,
                      ),
                      (anchor.top - h - 6).clamp(0.0, stage.size.height - h),
                      w,
                      h,
                    );
                  }
                  if (owner == null &&
                      ref.watch(selectPromptModeProvider) ==
                          SelectPromptMode.inline) {
                    commandRect = stage.inlineCommands(
                      ScreenHands.handHeight(stage.size),
                    );
                  }
                  final effects =
                      CyberSkin.isOn &&
                      !MediaQuery.disableAnimationsOf(context);
                  final tools = FieldTools(
                    compact: stage.compactTools,
                    input: _input,
                    panel: panel,
                    duelist: duelist,
                    camera:
                        (game?.currentPreset ?? CameraPreset.overview).label,
                    effects: CyberSkin.isOn,
                    onTool: _tool,
                  );
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      Positioned.fromRect(
                        key: const ValueKey('duel-world'),
                        rect: stage.world,
                        child: MouseRegion(
                          onEnter: (_) => _hoverTable(true),
                          onExit: (_) => _hoverTable(false),
                          child: game == null
                              ? const Center(
                                  child: CircularProgressIndicator(
                                    color: HudTheme.cyan,
                                  ),
                                )
                              : FieldScene(
                                  key: ObjectKey(game),
                                  game: game,
                                  hoverEnabled: owner == null,
                                  input: _input,
                                  onError: (error) {
                                    if (game == _game) _failScene(error);
                                  },
                                ),
                        ),
                      ),
                      if (effects) const Positioned.fill(child: CyberOverlay()),
                      for (final self in [true, false])
                        StageLayer(
                          key: ValueKey('duel-life-$self'),
                          rect: stage.life(self),
                          scale: stage.life(self).width / 192,
                          child: IgnorePointer(
                            child: FieldScore(
                              self: self,
                              players: widget.players,
                            ),
                          ),
                        ),
                      Positioned.fill(
                        child: game == null
                            ? (hud.turnCount <= 1 &&
                                      ref.watch(
                                        duelBoardProvider.select(
                                          (b) =>
                                              b.drawAnimationTick > 0 ||
                                              (b.fieldCards.isEmpty &&
                                                  (b.selfHand.length >= 5 ||
                                                      b.opponentHand.length >=
                                                          5)),
                                        ),
                                      )
                                  ? const SizedBox.shrink()
                                  : ScreenHands(input: _input))
                            : ValueListenableBuilder<int>(
                                valueListenable: game.handRevision,
                                builder: (_, _, _) => ScreenHands(
                                  input: _input,
                                  stage: game.handStage,
                                  selfDeal: game.selfDeal,
                                  opponentDeal: game.opponentDeal,
                                ),
                              ),
                      ),
                      StageLayer(
                        rect: stage.tools,
                        scale: stage.toolsScale,
                        child: tools,
                      ),
                      WorldStageLayer(
                        world: stage.world,
                        position: const Offset(-3.82, .55),
                        worldSize: const Size(.54, 2.25),
                        designSize: const Size(44, 220),
                        child: const FieldResponse(),
                      ),
                      WorldStageLayer(
                        world: stage.world,
                        position: DuelStage.communicationOrigin,
                        worldSize: const Size(.50, 1.04),
                        designSize: const Size(44, 88),
                        child: FieldTools(
                          input: _input,
                          panel: panel,
                          compact: false,
                          duelist: duelist,
                          camera: null,
                          effects: false,
                          onTool: _tool,
                          communication: true,
                        ),
                      ),
                      WorldStageLayer(
                        world: stage.world,
                        position: DuelStage.railOrigin,
                        worldSize: const Size(.56, 2.60),
                        designSize: const Size(75, 268),
                        child: FieldRail(input: _input),
                      ),
                      StageLayer(
                        rect: commandRect,
                        scale: commandRect.height / 78,
                        child: FieldCommands(input: _input),
                      ),
                      if (showDrawer || zone != null)
                        StageLayer(
                          key: ValueKey(zone ?? 'field-drawer'),
                          rect: stage.drawer(keyboard),
                          scale: stage.panelScale,
                          child: RoomReveal(
                            from: const Offset(.18, 0),
                            child: zone != null
                                ? _pile(zone, duelist)
                                : FieldDrawer(
                                    panel: panel,
                                    input: _input,
                                    draft: _draft,
                                  ),
                          ),
                        ),
                      if (code != null)
                        StageLayer(
                          key: ValueKey(code),
                          rect: stage.detail,
                          scale: stage.panelScale,
                          child: RoomReveal(
                            from: const Offset(-.18, 0),
                            child: _detail(code, stage.detailImageWidth),
                          ),
                        ),
                      if (banner != null)
                        Positioned.fromRect(
                          rect: stage.world,
                          child: Stack(children: [PhaseBanner(phase: banner)]),
                        ),
                      ...feedback,
                      StageLayer(
                        key: const ValueKey('duel-prompt'),
                        rect: Offset.zero & stage.size,
                        scale: stage.panelScale,
                        child: MediaQuery(
                          data: MediaQuery.of(context).copyWith(
                            size: stage.size / stage.panelScale,
                            viewInsets:
                                MediaQuery.viewInsetsOf(context) /
                                stage.panelScale,
                          ),
                          child: const DuelSelectOverlay(modalOnly: true),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _detail(int code, double imageWidth) => Consumer(
    builder: (_, ref, _) {
      ref.watch(duelCardInfoProvider.select((s) => s.version));
      return CardDetailInspector(
        code: code,
        info:
            ref.read(duelCardInfoProvider.notifier).getCardInfo(code) ??
            ref.watch(inspectorProvider).inspectedCardInfo,
        onClose: ref.read(inspectorProvider.notifier).dismissInspector,
        width: double.infinity,
        maxCardWidth: imageWidth,
        style: HudTheme.cardDetailInspectorStyle,
      );
    },
  );

  Widget _pile(String zone, bool duelist) => Consumer(
    builder: (_, ref, _) {
      final board = ref.watch(duelBoardProvider);
      final generation = ref.watch(selectProvider.select((s) => s.generation));
      final actions = duelist
          ? ref.watch(multiCardActionsProvider(zone))
          : const <ActionMenuEntry>[];
      return MultiCardInspector(
        zoneKey: zone,
        entries: ref.watch(multiCardEntriesProvider(zone)),
        actions: [
          for (final entry in actions)
            ActionMenuEntry(
              label: entry.label,
              onTap: () => _input.execute(entry, generation, null),
            ),
        ],
        activatableSequences: ref.watch(
          multiCardActivatableSequencesProvider(zone),
        ),
        selectedSequence: ref
            .watch(inspectorProvider)
            .selectedMultiCardSequence,
        recordedCount: math.max(
          ref.read(duelBoardProvider.notifier).zoneHiddenCount(zone),
          board.getZoneCodes(zone).length,
        ),
        isDuelist: duelist,
        onCardTap: _input.inspectEntry,
        onClose: ref.read(inspectorProvider.notifier).closeMultiCardInspector,
      );
    },
  );

  List<Widget> _feedback(bool duelist, double scale) {
    final random = ref.watch(randomEventProvider);
    final confirm = ref.watch(cardConfirmProvider);
    final panel = confirm.confirmPanel;
    final first = ref.watch(duelRoomProvider.select((r) => r.isFirstTurn));

    final mine = ref.watch(duelBoardProvider.select((s) => s.myController));
    final waiting = ref.watch(
      selectProvider.select((s) => s.isWaitingForInput),
    );
    if (panel != null || confirm.isFloatPreview) {
      ref.watch(duelCardInfoProvider);
    }
    String name(int code) =>
        ref.read(duelCardInfoProvider.notifier).getCardInfo(code)?.name ??
        'Card #$code';
    return [
      if (!_turnHintDismissed && _banner == null && first != null)
        IgnorePointer(
          key: const ValueKey('turn-order-hint'),
          child: Center(
            child: TurnOrderHint(
              isFirst: first,
              isDuelist: duelist,
              scale: scale,
              onShown: duelist ? _playTurnHint : () => _turnHintPlayed = true,
              onDismiss: () => setState(() => _turnHintDismissed = true),
            ),
          ),
        ),

      if (!waiting)
        Center(
          child: NoticeToast(
            scale: scale,
            notice: ref.watch(duelLogProvider.select((s) => s.notice)),
          ),
        ),
      RandomEventOverlay(
        event: random.event,
        tick: random.tick,
        isSelf: random.event?.player == mine,
      ),
      if (confirm.isFloatPreview)
        Align(
          alignment: confirm.floatPreviewOwner == mine
              ? const Alignment(.68, .5)
              : const Alignment(.68, -.5),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: ConfirmFloatingCard(
              codes: confirm.floatPreviewCodes,
              currentIndex: confirm.floatPreviewIndex,
              title: confirm.floatPreviewIsExtra ? '额外卡组顶部' : '卡组顶部',
              cardNameBuilder: name,
              onDismiss: ref
                  .read(cardConfirmProvider.notifier)
                  .dismissConfirmPanel,
            ),
          ),
        ),
      if (panel != null)
        ColoredBox(
          color: Colors.black.withValues(alpha: .65),
          child: ConfirmCardsDialog(
            title: panel.title,
            codes: panel.codes,
            cardNameBuilder: name,
            onDismiss: ref
                .read(cardConfirmProvider.notifier)
                .dismissConfirmPanel,
          ),
        ),
    ];
  }
}
