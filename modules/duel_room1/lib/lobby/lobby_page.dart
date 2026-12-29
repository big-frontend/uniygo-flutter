import 'package:biz/widgets/room_banlist.dart';
import 'dart:async';

import 'package:biz/service_providers.dart';
import 'package:biz/widgets/ai/ai_bots.dart';
import 'package:biz/widgets/ai/ai_deck_picker.dart';
import 'package:biz/widgets/duel_recording_toggle.dart';
import 'package:biz/duel/chat/duel_chat_provider.dart';
import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/duel/states/duel_room_state.dart';
import 'package:biz/route.dart';
import 'package:duel_room1/lobby/widgets/deck_selector.dart';
import 'package:duel_room1/lobby/widgets/invite_dialog.dart';
import 'package:duel_room1/lobby/widgets/lobby_chat_dialog.dart';
import 'package:duel_room1/lobby/widgets/playerslot.dart';
import 'package:duelink/duelink.dart' hide ConnectionState;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:duel_room1/duel_room_layout.dart';
import 'package:duel_room1/lobby/widgets/room_info_panel.dart';
import 'package:duel_room1/theme/duel_theme.dart';
import 'package:duel_room1/widgets/arena.dart';

/// 决斗准备页，操作栏常驻，座位与规则可一起滚动。
class LobbyPage extends ConsumerStatefulWidget {
  const LobbyPage({
    super.key,
    this.roomId,
    this.serverHost,
    this.serverPort,
    this.isAiRoom = false,
    this.aiBotsLoader,
  });

  /// 路由参数优先（等待室状态可能被阶段刷新重置）。
  final String? roomId;

  /// 房间所在服务器（写进邀请二维码 / 分享链接）。
  final String? serverHost;
  final int? serverPort;

  /// 人机房间：额外提供「添加 AI」（选择/查看卡组后往聊天发送 /ai 让 AI 入座）。
  final bool isAiRoom;

  /// 测试注入：覆盖从包资源加载 WindBot 目录。
  final Future<List<AiBotInfo>> Function()? aiBotsLoader;

  @override
  ConsumerState<LobbyPage> createState() => _LobbyPageState();
}

class _LobbyPageState extends ConsumerState<LobbyPage> {
  /// 卡组列表首载是否已结束（区分「加载中」与「真空」）。
  bool _deckListLoadFinished = false;

  /// 进房自动发送随机 `/ai` 只触发一次。
  bool _autoCallAiSent = false;

  @override
  void initState() {
    super.initState();
    // biz 侧没有暴露卡组列表加载状态：notifier 构建时自发 loadDecks，
    // 这里复跑同一公开入口，以其返回作为「首载结束」信号
    // （幂等重读；成功/失败都会返回，失败另有 errorMessage 渠道提示）。
    unawaited(() async {
      try {
        await ref.read(duelRoomProvider.notifier).loadDecks();
      } catch (_) {
        // loadDecks 内部已兜底（失败走 errorMessage），这里仅防御。
      }
      if (mounted) {
        setState(() => _deckListLoadFinished = true);
      }
    }());
  }

  /// 编辑当前所选卡组：打开卡组编辑器，保存后刷新卡组校验。
  ///
  /// 路由参数用通用 Map 传递（不依赖卡组编辑器的类型）：
  /// `initialDeckName` / `noCheckDeck` / `lfTableHash` /
  /// `lockDeckSelection` / `lockDeckName`；返回值同为 Map，
  /// 含 `saved`（bool）。
  Future<void> _onEditDeck(BuildContext context, WidgetRef ref) async {
    final controller = ref.read(duelRoomProvider.notifier);
    final roomState = ref.read(duelRoomProvider);
    final opts = roomState.roomOptions;
    final selected = roomState.availableDecks
        .where((d) => d.deckName == roomState.selectedDeckName)
        .firstOrNull;
    final cloudDeckId = selected?.cloudDeckId;
    final result = await context.push<Map<String, Object?>>(
      '/deck-editor',
      extra: <String, Object?>{
        'initialDeckName': roomState.selectedDeckName,
        'cloudDeckId': ?cloudDeckId,
        if (opts != null) 'noCheckDeck': opts.noCheckDeck,
        if (opts != null) 'lfTableHash': opts.lfTableHash,
        'lockDeckSelection': true,
        'lockDeckName': true,
      },
    );
    // 跨页 await 之后 context 可能已卸载。
    if (!context.mounted) return;
    if (result?['saved'] == true) {
      await controller.refreshSelectedDeckValidation();
    }
  }

  Future<void> _onToggleReady(BuildContext context, WidgetRef ref) async {
    final error = await ref.read(duelRoomProvider.notifier).toggleReady();
    if (error != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  void _callAi([String command = '/ai']) {
    ref.read(duelChatProvider.notifier).sendChat(command);
  }

  /// 打开 AI 卡组选择器；选中后先移除当前 AI，再发送随机或指定卡组指令。
  Future<void> _openAiPicker() async {
    final List<AiBotInfo> bots;
    try {
      bots = await (widget.aiBotsLoader ?? loadAiBots)();
    } catch (error) {
      debugPrint('LobbyPage: 加载 AI 卡组列表失败: $error');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('加载 AI 卡组列表失败')));
      }
      return;
    }
    if (!mounted) return;
    AiCardLoader? cardLoader;
    try {
      cardLoader = ref.read(dataServiceProvider).getCard;
    } catch (_) {
      cardLoader = null;
    }
    final selection = await showAiDeckPicker(
      context,
      bots: bots,
      cardLoader: cardLoader,
    );
    if (selection == null || !mounted) return;
    await _replaceAi(selection.deck);
  }

  /// 移除房间内当前 AI 后，发送 `/ai` 或 `/ai <卡组>` 召唤新 AI。
  Future<void> _replaceAi(String? deck) async {
    final room = ref.read(duelRoomProvider);
    final controller = ref.read(duelRoomProvider.notifier);
    final selfSlot = room.selfType.slot;
    final opponents = room.players
        .where((p) => p.pos >= 0 && p.pos <= 3 && p.pos != selfSlot)
        .toList();
    if (opponents.isNotEmpty) {
      for (final player in opponents) {
        controller.kickPlayer(player.pos);
      }
      await Future<void>.delayed(const Duration(milliseconds: 300));
      if (!mounted) return;
    }
    _callAi(deck == null ? '/ai' : '/ai $deck');
  }

  @override
  Widget build(BuildContext context) {
    final room = ref.watch(duelRoomProvider);
    final controller = ref.read(duelRoomProvider.notifier);
    final stage = room.stage;
    // 进入 AI 房默认自动发送随机 `/ai`，想指定卡组可在等待室点「添加 AI」更换。
    if (widget.isAiRoom && !_autoCallAiSent && stage is RoomInLobby) {
      _autoCallAiSent = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (ref.read(duelRoomProvider).stage is! RoomInLobby) return;
        _callAi('/ai');
      });
    }
    final opts =
        room.roomOptions ?? (stage is RoomInLobby ? stage.options : null);
    final name = room.roomName?.trim();
    final id = widget.roomId ?? room.roomId;
    return Arena(
      child: DuelRoomViewport(
        child: LayoutBuilder(
          builder: (context, box) {
            final spec = DuelRoomLayout.of(context);
            final s = spec.stageBodyScale;
            // 桌面式分栏：宽屏按桌面比例，极窄竖屏才退回单列避免溢出。
            final wide = box.maxWidth >= 640;
            final compact = wide && box.maxHeight < 540;
            final inset = compact ? 12.0 : spec.stageInset;
            final players = ArenaPanel(
              padding: EdgeInsets.all(spec.stagePanelPadding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ArenaSection(
                    Icons.groups_2_outlined,
                    '决斗者',
                    trailing: Text(
                      '${room.players.length} / ${opts?.mode == RoomMode.tag ? 4 : 2}    ·    观战 ${room.observerCount}',
                      style: TextStyle(
                        color: DuelTheme.textSecondary,
                        fontSize: 13 * s,
                      ),
                    ),
                  ),
                  SizedBox(height: 16 * s),
                  _matchup(room, controller, 0, spec),
                  if (opts?.mode == RoomMode.tag ||
                      room.players.any((p) => p.pos >= 2 && p.pos <= 3)) ...[
                    SizedBox(height: 10 * s),
                    _matchup(room, controller, 2, spec),
                  ],
                  if (room.selfType.isDuelist) ...[
                    SizedBox(height: 24 * s),
                    DeckSelector(
                      enabled: !room.isSelfReady,
                      recordingToggle: Theme(
                        data: Theme.of(context).copyWith(
                          listTileTheme: const ListTileThemeData(
                            textColor: DuelTheme.textBody,
                          ),
                        ),
                        child: DuelRecordingToggle(scale: s),
                      ),
                      decks: room.availableDecks,
                      deckListLoading: !_deckListLoadFinished,
                      selectedDeckName: room.selectedDeckName,
                      selfType: room.selfType,
                      onSelectDeck: (value) async {
                        if (value == null) return;
                        final result = await controller.selectDeck(value);
                        if (mounted && result.error != null) {
                          controller.setErrorText(result.error!);
                        }
                      },
                      onEditDeck: () => _onEditDeck(context, ref),
                      invalidationResult: room.invalidationDeckResult,
                      invalidationCardCount: room.invalidationCardCount,
                    ),
                  ],
                ],
              ),
            );
            final rules = opts == null
                ? null
                : RoomBanlist(
                    hash: opts.lfTableHash,
                    builder: (table, status, retry) => RoomInfoPanel(
                      opts: opts,
                      lfTable: table,
                      downloadStatus: status,
                      onDownload: retry,
                      cardLoader: ref.read(dataServiceProvider).getCard,
                    ),
                  );
            Widget tool(
              String key,
              String label,
              IconData icon,
              VoidCallback onPressed,
            ) => IconButton(
              key: ValueKey(key),
              tooltip: label,
              icon: Icon(icon),
              onPressed: onPressed,
              style: IconButton.styleFrom(
                fixedSize: Size.square(48 * s.clamp(1.0, 1.3)),
                iconSize: 22 * s.clamp(1.0, 1.3),
                foregroundColor: DuelTheme.gold,
                backgroundColor: DuelTheme.panelHigh,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            );
            final actions = Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.end,
              children: [
                if (id != null && id.isNotEmpty)
                  tool(
                    'waiting-invite',
                    '邀请好友',
                    Icons.person_add_alt_1_rounded,
                    () => showInviteFriendDialog(
                      context,
                      id,
                      host: widget.serverHost,
                      port: widget.serverPort,
                    ),
                  ),
                tool(
                  'waiting-chat',
                  '房间聊天',
                  Icons.chat_bubble_outline,
                  () => showLobbyChat(context),
                ),
                tool(
                  'waiting-settings',
                  '设置',
                  Icons.settings_outlined,
                  () => context.push(Routes.settings),
                ),
              ],
            );
            final title = name?.isNotEmpty == true ? name! : '决斗准备';
            final header = Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 48,
                vertical: compact ? 4 : 12 * s,
              ),
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: DuelTheme.display.copyWith(
                  color: DuelTheme.gold,
                  fontSize: compact ? 22 : spec.stageTitleSize,
                ),
              ),
            );
            final controls = _controls(room, controller, spec);
            final footer = LayoutBuilder(
              builder: (context, bounds) {
                if (bounds.maxWidth < 640) {
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      controls,
                      const SizedBox(height: 6),
                      Align(alignment: Alignment.centerRight, child: actions),
                    ],
                  );
                }
                // 空间足够时主操作居中，窄窗口优先为右侧工具留位。
                final toolsWidth =
                    (id?.isNotEmpty == true ? 3 : 2) *
                    (48 * s.clamp(1.0, 1.3) + 8);
                return Row(
                  children: [
                    if (bounds.maxWidth >= 600 * s + 2 * toolsWidth)
                      SizedBox(width: toolsWidth),
                    Expanded(child: Center(child: controls)),
                    SizedBox(width: toolsWidth, child: actions),
                  ],
                );
              },
            );
            return Padding(
              padding: EdgeInsets.fromLTRB(
                inset,
                compact ? 2 : 32 * spec.stageScale,
                inset,
                compact ? 6 : 28 * spec.stageScale,
              ),
              child: ConstrainedBox(
                key: const ValueKey('lobby-layout'),
                constraints: BoxConstraints(maxWidth: spec.stageMaxWidth),
                child: Column(
                  children: [
                    header,
                    Expanded(
                      child: LayoutBuilder(
                        key: const ValueKey('waiting-room-content'),
                        builder: (context, bounds) {
                          // 面板按实际内容测高，仅在高度不足时整体等比收缩。
                          return FittedBox(
                            fit: BoxFit.scaleDown,
                            child: SizedBox(
                              width: wide ? bounds.maxWidth : 520,
                              child: rules == null
                                  ? players
                                  : wide
                                  ? Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Expanded(flex: 60, child: players),
                                        SizedBox(width: 20 * s),
                                        Expanded(flex: 36, child: rules),
                                      ],
                                    )
                                  : Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        players,
                                        SizedBox(height: 10 * s),
                                        rules,
                                      ],
                                    ),
                            ),
                          );
                        },
                      ),
                    ),
                    SizedBox(height: 10 * s),
                    footer,
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _matchup(
    DuelRoomState room,
    DuelRoomNotifier controller,
    int first,
    DuelRoomLayoutSpec spec,
  ) {
    final s = spec.stageBodyScale;
    Widget seat(int index) {
      final player = room.players.where((p) => p.pos == index).firstOrNull;
      final me = room.selfType.slot == index;
      return PlayerSlot(
        player: player,
        seat: index,
        isMe: me,
        canKick: player != null && room.isHost && !me && !player.host,
        onKick: () => controller.kickPlayer(index),
      );
    }

    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth < 400) {
          return Column(
            children: [
              seat(first),
              SizedBox(height: 10 * s),
              seat(first + 1),
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: seat(first)),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 11 * s),
              child: Text(
                'VS',
                style: DuelTheme.display.copyWith(
                  fontSize: 22 * s,
                  color: DuelTheme.gold,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
            Expanded(child: seat(first + 1)),
          ],
        );
      },
    );
  }

  Widget _controls(
    DuelRoomState room,
    DuelRoomNotifier controller,
    DuelRoomLayoutSpec spec,
  ) {
    final player = room.selfType.isDuelist;
    final showAi =
        widget.isAiRoom &&
        (room.stage is RoomInLobby || room.stage is RoomJoined) &&
        room.selfType != PlayerType.unknown;
    final s = spec.stageBodyScale;
    return Padding(
      key: const ValueKey('waiting-room-controls'),
      padding: EdgeInsets.zero,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!player && room.selfType != PlayerType.observer)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                '正在连接房间…',
                style: TextStyle(color: DuelTheme.textBody),
              ),
            )
          else ...[
            if (room.isSelfReady)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  room.isAllReady ? '全员就绪，等待开局…' : '已准备，等待其他决斗者…',
                  style: TextStyle(color: DuelTheme.ready, fontSize: 14 * s),
                ),
              ),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: ((player ? 412 : 230) + (showAi ? 180 : 0)) * s,
              ),
              child: Row(
                children: [
                  if (player) ...[
                    Expanded(
                      flex: 4,
                      child: ArenaAction(
                        label: '观战',
                        icon: Icons.visibility_outlined,
                        primary: false,
                        onPressed: controller.becomeObserver,
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  if (showAi) ...[
                    Expanded(
                      flex: 5,
                      child: ArenaAction(
                        key: const ValueKey('waiting-call-ai'),
                        label: '添加 AI',
                        icon: Icons.smart_toy_outlined,
                        primary: false,
                        onPressed: _openAiPicker,
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  if (player) ...[
                    Expanded(
                      flex: 6,
                      child: ArenaAction(
                        key: const ValueKey('waiting-room-ready'),
                        label: room.isSelfReady ? '取消准备' : '准备',
                        icon: room.isSelfReady
                            ? Icons.undo_rounded
                            : Icons.check_rounded,
                        onPressed: () => _onToggleReady(context, ref),
                      ),
                    ),
                  ] else
                    Expanded(
                      child: ArenaAction(
                        label: '加入对战',
                        icon: Icons.person_add_alt_1,
                        onPressed: controller.becomeDuelist,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
