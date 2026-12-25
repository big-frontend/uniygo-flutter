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
import 'widgets/flat_field.dart';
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

  /// 浏览器异步获取 WebGPU 设备，设备不可用时沿用本局状态切换到透视兼容场地。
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
  bool _flat = false;
  bool _turnHintDismissed = false;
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
    if (_flat) setState(() => _flat = false);
    try {
      await widget.initializeGpu();
      if (!mounted) return;
      final game = Duel3DGame(
        screenHud: true,
        myController: ref.read(duelBoardProvider).myController,
      );
      setState(() => _game = game);
      await game.sceneReady;
      if (mounted && game == _game) widget.onSceneReady?.call();
    } catch (error) {
      _fallback(error);
    }
  }

  void _fallback(Object error) {
    if (!mounted || _flat) return;
    debugPrint('3D 场地不可用，切换至平面场地：$error');
    _game?.detachPlayback();
    setState(() {
      _game = null;
      _flat = true;
    });
    widget.onSceneReady?.call();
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
      case RoomTool.retry:
        if (_flat) unawaited(_startScene());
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
      setState(() => _banner = next);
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
    final owner = ref.watch(actionMenuProvider);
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
                  if (game != null && game.isSceneReady) {
                    if (owner is HandMenu) {
                      cardRect = game.handCardScreenRect(
                        owner.sequence,
                        stage.world.size,
                      );
                    }
                    if (owner is FieldMenu) {
                      cardRect = game.fieldCardScreenRect(
                        owner.card.zoneKey,
                        stage.world.size,
                      );
                    }
                  }
                  if (cardRect == null && owner != null) {
                    Offset? local;
                    if (owner is HandMenu) {
                      final board = ref.read(duelBoardProvider);
                      final at = Field3DLayout.handFanTarget(
                        owner.sequence,
                        board.selfHand.length,
                        self: true,
                      );
                      local = MatrixUtils.transformPoint(
                        TableProjection.plane(stage.world.size, at.y),
                        Offset(at.x, at.z) * TableProjection.unit,
                      );
                    } else if (owner is FieldMenu) {
                      final board = ref.read(duelBoardProvider);
                      final slot = Field3DLayout.buildSlots(board.myController)
                          .where((s) => s.slotKeys.contains(owner.card.zoneKey))
                          .firstOrNull;
                      if (slot != null) {
                        local = MatrixUtils.transformPoint(
                          TableProjection.plane(stage.world.size, 0),
                          Offset(slot.center.x, slot.center.z) *
                              TableProjection.unit,
                        );
                      }
                    }
                    if (local != null) {
                      cardRect = Rect.fromCenter(
                        center: stage.world.size.center(Offset.zero) + local,
                        width: 50,
                        height: 60,
                      );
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
                  final effects =
                      CyberSkin.isOn &&
                      !MediaQuery.disableAnimationsOf(context);
                  final tools = FieldTools(
                    compact: stage.compactTools,
                    input: _input,
                    panel: panel,
                    duelist: duelist,
                    camera: _flat
                        ? null
                        : (game?.currentPreset ?? CameraPreset.overview).label,
                    effects: CyberSkin.isOn,
                    onTool: _tool,
                  );
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      for (final self in [false, true])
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
                      Positioned.fromRect(
                        key: const ValueKey('duel-world'),
                        rect: stage.world,
                        child: MouseRegion(
                          onEnter: (_) => _hoverTable(true),
                          onExit: (_) => _hoverTable(false),
                          child: _flat
                              ? FlatField(input: _input)
                              : game == null
                              ? const Center(
                                  child: CircularProgressIndicator(
                                    color: HudTheme.cyan,
                                  ),
                                )
                              : FieldScene(
                                  key: ObjectKey(game),
                                  game: game,
                                  input: _input,
                                  onError: _fallback,
                                ),
                        ),
                      ),
                      if (effects) const Positioned.fill(child: CyberOverlay()),
                      StageLayer(
                        rect: stage.tools,
                        scale: stage.controlScale,
                        child: tools,
                      ),
                      StageLayer(
                        rect: stage.response,
                        scale: stage.response.width / 116,
                        child: const FieldResponse(),
                      ),
                      StageLayer(
                        rect: stage.rail,
                        scale: stage.rail.height / 268,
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
                            child: _detail(code),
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

  Widget _detail(int code) => Consumer(
    builder: (_, ref, _) {
      ref.watch(duelCardInfoProvider.select((s) => s.version));
      return CardDetailInspector(
        code: code,
        info:
            ref.read(duelCardInfoProvider.notifier).getCardInfo(code) ??
            ref.watch(inspectorProvider).inspectedCardInfo,
        onClose: ref.read(inspectorProvider.notifier).dismissInspector,
        width: double.infinity,
        maxCardWidth: 172,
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
        recordedCount: zone == 'opp_extra'
            ? board.oppExtra
            : board.getZoneCodes(zone).length,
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
          child: Center(
            child: TurnOrderHint(
              isFirst: first,
              isDuelist: duelist,
              scale: scale,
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
