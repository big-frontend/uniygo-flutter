import 'dart:async';

import 'package:biz/service_providers.dart';
import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/duel/states/duel_room_state.dart';
import 'package:biz/route.dart';
import 'package:duel_room1/lobby/widgets/deck_selector.dart';
import 'package:duel_room1/lobby/widgets/playerslot.dart';
import 'package:duelink/duelink.dart' hide ConnectionState;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:duel_room1/lobby/widgets/room_info_panel.dart';
import 'package:duel_room1/theme/duel_theme.dart';
import 'package:duel_room1/widgets/arena.dart';

/// 决斗准备页，操作栏常驻，座位与规则可一起滚动。
class LobbyPage extends ConsumerStatefulWidget {
  const LobbyPage({super.key});

  @override
  ConsumerState<LobbyPage> createState() => _LobbyPageState();
}

class _LobbyPageState extends ConsumerState<LobbyPage> {
  /// 卡组列表首载是否已结束（区分「加载中」与「真空」）。
  bool _deckListLoadFinished = false;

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
    final result = await context.push<Map<String, Object?>>(
      '/deck-editor',
      extra: <String, Object?>{
        'initialDeckName': roomState.selectedDeckName,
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

  Future<void> _copyInvite(String id) async {
    try {
      await Clipboard.setData(ClipboardData(text: id));
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('已复制房间邀请码')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('无法复制，请手动记录邀请码')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final room = ref.watch(duelRoomProvider);
    final controller = ref.read(duelRoomProvider.notifier);
    final stage = room.stage;
    final opts =
        room.roomOptions ?? (stage is RoomInLobby ? stage.options : null);
    final name = room.roomName?.trim();
    final id = room.roomId;
    final players = ArenaPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ArenaSection(
            Icons.groups_2_outlined,
            '决斗者',
            trailing: Text(
              '${room.players.length} / ${opts?.mode == RoomMode.tag ? 4 : 2}    ·    观战 ${room.observerCount}',
              style: const TextStyle(
                color: DuelTheme.textSecondary,
                fontSize: 13,
              ),
            ),
          ),
          const SizedBox(height: 16),
          _matchup(room, controller, 0),
          if (opts?.mode == RoomMode.tag ||
              room.players.any((p) => p.pos >= 2 && p.pos <= 3)) ...[
            const SizedBox(height: 10),
            _matchup(room, controller, 2),
          ],
          if (room.selfType.isDuelist) ...[
            const SizedBox(height: 24),
            DeckSelector(
              enabled: !room.isSelfReady,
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
            ),
          ],
        ],
      ),
    );
    final rules = opts == null
        ? null
        : RoomInfoPanel(
            opts: opts,
            lfTable: controller.getLfTable(opts.lfTableHash),
            cardLoader: ref.watch(dataServiceProvider).getCard,
          );
    return Arena(
      child: LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth >= 860;
          final inset = wide ? 60.0 : 16.0;
          return Padding(
            padding: EdgeInsets.fromLTRB(
              inset,
              box.maxHeight > 590 ? 32 : 8,
              inset,
              box.maxHeight > 590 ? 28 : 8,
            ),
            child: ConstrainedBox(
              key: const ValueKey('lobby-layout'),
              constraints: const BoxConstraints(maxWidth: 984),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        key: const ValueKey('waiting-room-content'),
                        children: [
                          Stack(
                            alignment: Alignment.center,
                            children: [
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 55,
                                ),
                                child: Center(
                                  child: ArenaHeading(
                                    name?.isNotEmpty == true ? name! : '决斗准备',
                                    'DUEL ROOM',
                                    size: wide ? 38 : 27,
                                  ),
                                ),
                              ),
                              Align(
                                alignment: Alignment.centerRight,
                                child: IconButton(
                                  key: const ValueKey('waiting-settings'),
                                  tooltip: '设置',
                                  style: IconButton.styleFrom(
                                    foregroundColor: DuelTheme.textBody,
                                    backgroundColor: DuelTheme.panelHigh,
                                  ),
                                  icon: const Icon(
                                    Icons.settings_outlined,
                                    size: 21,
                                  ),
                                  onPressed: () =>
                                      context.push(Routes.settings),
                                ),
                              ),
                            ],
                          ),
                          if (id != null && id.isNotEmpty)
                            TextButton.icon(
                              onPressed: () => _copyInvite(id),
                              style: TextButton.styleFrom(
                                foregroundColor: DuelTheme.gold,
                              ),
                              label: Text(
                                '邀请码  $id',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              icon: const Icon(Icons.copy_rounded, size: 15),
                            )
                          else
                            const SizedBox(height: 22),
                          if (wide && rules != null)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(flex: 60, child: players),
                                const SizedBox(width: 20),
                                Expanded(flex: 36, child: rules),
                              ],
                            )
                          else ...[
                            players,
                            if (rules != null) ...[
                              const SizedBox(height: 14),
                              rules,
                            ],
                          ],
                          const SizedBox(height: 16),
                        ],
                      ),
                    ),
                  ),
                  _controls(room, controller, box.maxWidth),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _matchup(DuelRoomState room, DuelRoomNotifier controller, int first) {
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
              const SizedBox(height: 10),
              seat(first + 1),
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: seat(first)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 11),
              child: Text(
                'VS',
                style: DuelTheme.display.copyWith(
                  fontSize: 22,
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
    double width,
  ) {
    final player = room.selfType.isDuelist;
    return Padding(
      key: const ValueKey('waiting-room-controls'),
      padding: EdgeInsets.only(right: width < 540 ? 52 : 0),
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
                  style: const TextStyle(color: DuelTheme.ready),
                ),
              ),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: player ? 412 : 230),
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
