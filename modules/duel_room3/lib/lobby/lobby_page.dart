import 'package:biz/widgets/room_banlist.dart';
import 'package:biz/widgets/duel_recording_toggle.dart';
import 'package:biz/duel/chat/duel_chat_provider.dart';
import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/duel/states/duel_room_state.dart';
import 'package:biz/service_providers.dart';
import 'package:biz/route.dart';
import 'package:biz/widgets/ai/ai_bots.dart';
import 'package:biz/widgets/ai/ai_deck_picker.dart';
import 'package:biz/widgets/banlist_detail_dialog.dart';
import 'package:duelink/duelink.dart' hide CardInfo, ConnectionState;
import 'package:resource_data/lf_table.dart';
import 'package:flutter/material.dart';
import '../widgets/room_dialog.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'widgets/invite_dialog.dart';
import 'widgets/deck_check_dialog.dart';
import '../widgets/duel_backdrop.dart';
import '../theme/duel_style.dart';
import 'widgets/room_actions.dart';
import '../widgets/matchup.dart';
import '../widgets/room_layout.dart';
import '../theme/hud_theme.dart';
import 'widgets/room_info_card.dart';
import 'widgets/spectator_list_card.dart';
import 'widgets/spectator_stack_icon.dart';
import 'room_chat_launcher.dart';

Future<void> _onEditDeck(BuildContext context, WidgetRef ref) async {
  final controller = ref.read(duelRoomProvider.notifier);
  final roomState = ref.read(duelRoomProvider);
  final opts = roomState.roomOptions;
  final selected = roomState.availableDecks
      .where((d) => d.deckName == roomState.selectedDeckName)
      .firstOrNull;
  final cloudDeckId = selected?.cloudDeckId;
  final result = await context.push<Map<String, Object?>>(
    Routes.deckEditor,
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

class LobbyPage3D extends ConsumerStatefulWidget {
  const LobbyPage3D({
    super.key,
    this.roomId,
    this.roomName,
    this.serverHost,
    this.serverPort,
    this.isAiRoom = false,
    this.aiBotsLoader,
  });

  /// 建房/进房链路携带的房间邀码与房间名（路由参数注入，避免房间状态被阶段刷新重置）。
  final String? roomId;
  final String? roomName;

  /// 房间所在服务器（写进邀请二维码，扫码方据此推断环境）。
  final String? serverHost;
  final int? serverPort;

  /// 人机对战房间：底栏额外提供「添加 AI」（选择/查看卡组后往聊天室发 /ai 入座）。
  final bool isAiRoom;

  /// 测试注入：覆盖从包资源加载 WindBot 目录。
  final Future<List<AiBotInfo>> Function()? aiBotsLoader;

  @override
  ConsumerState<LobbyPage3D> createState() => _LobbyPage3DState();
}

class _LobbyPage3DState extends ConsumerState<LobbyPage3D> {
  bool _pending = false;

  /// 进房自动发送随机 `/ai` 只触发一次。
  bool _autoCallAiSent = false;

  Future<void> _toggleReady() async {
    if (_pending) return;
    setState(() => _pending = true);
    try {
      final error = await ref.read(duelRoomProvider.notifier).toggleReady();
      if (mounted && error != null) _report(error);
    } catch (error) {
      if (mounted) _report('准备失败，$error');
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  void _report(String error) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(error)));
  }

  /// 打开 AI 卡组选择器；选中后先移除当前 AI，再发送随机或指定卡组指令。
  Future<void> _openAiPicker() async {
    final List<AiBotInfo> bots;
    try {
      bots = await (widget.aiBotsLoader ?? loadAiBots)();
    } catch (_) {
      if (mounted) _report('加载 AI 卡组列表失败');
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
    ref
        .read(duelChatProvider.notifier)
        .sendChat(deck == null ? '/ai' : '/ai $deck');
  }

  /// 观战列表弹窗（点右侧叠放头像入口打开）。
  Future<void> _openSpectators(DuelRoomState room) {
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: SpectatorListCard(
          observerCount: room.observerCount,
          selfIsObserver: !room.selfType.isDuelist,
          onClose: () => Navigator.of(dialogContext).pop(),
        ),
      ),
    );
  }

  void _openBanlist(LfTable table) {
    BanlistDetailDialog.show(
      context,
      lfTable: table,
      cardLoader: (_) async => null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final room = ref.watch(duelRoomProvider);
    final stage = room.stage;
    // 进入 AI 房默认自动发送随机 `/ai`，想指定卡组可在等待室点「添加 AI」更换。
    if (widget.isAiRoom && !_autoCallAiSent && stage is RoomInLobby) {
      _autoCallAiSent = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (ref.read(duelRoomProvider).stage is! RoomInLobby) return;
        ref.read(duelChatProvider.notifier).sendChat('/ai');
      });
    }
    final roomId = widget.roomId ?? room.roomId;
    final roomName = widget.roomName ?? room.roomName;
    final notifier = ref.read(duelRoomProvider.notifier);

    final invite = roomId == null
        ? null
        : () => showInviteDialog(
            context,
            roomId,
            host: widget.serverHost,
            port: widget.serverPort,
          );
    void checkDeck() => showDeckCheckDialog(context, room);
    return DuelRoomBackdrop(
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final layout = RoomLayout.of(box);
            final joined = stage is RoomInLobby || stage is RoomJoined;
            final count = room.players
                .where((p) => p.ready && p.pos >= 0 && p.pos <= 3)
                .length;
            final capacity = room.roomOptions?.mode == RoomMode.tag ? 4 : 2;
            return Padding(
              padding: EdgeInsets.symmetric(horizontal: layout.inset),
              child: Column(
                children: [
                  SizedBox(
                    height: layout.barHeight,
                    child: Row(
                      children: [
                        IconButton(
                          key: const ValueKey('waiting-exit'),
                          tooltip: '退出房间',
                          onPressed: () => Navigator.maybePop(context),
                          icon: const Icon(
                            Icons.arrow_back,
                            color: duelTextColor,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            '房间#${roomId ?? "—"}${roomName == null ? "" : "   $roomName"}',
                            style: HudTheme.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (invite != null)
                          IconButton(
                            key: const ValueKey('waiting-invite'),
                            tooltip: '邀请好友',
                            onPressed: invite,
                            icon: const Icon(
                              Icons.person_add_alt,
                              color: duelCyan,
                            ),
                          ),
                        IconButton(
                          key: const ValueKey('waiting-settings'),
                          tooltip: '设置',
                          onPressed: () => context.push(Routes.settings),
                          icon: const Icon(
                            Icons.settings_outlined,
                            color: duelTextColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(color: duelBtnLine, height: 1),
                  if (!layout.dense) ...[
                    SizedBox(height: layout.gap),
                    Text(
                      joined ? (room.isAllReady ? '即将开始决斗' : '等待就绪') : '正在连接房间',
                      style: HudTheme.title.copyWith(
                        fontSize: layout == RoomLayout.wide ? 30 : 24,
                        color: duelGold,
                        letterSpacing: 4,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '已准备  $count / $capacity',
                      style: HudTheme.body.copyWith(color: duelCyan),
                    ),
                  ],
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: layout.gap),
                      child: Matchup(
                        room: room,
                        lobby: true,
                        onInvite: invite,
                        onChangeDeck: _pending || room.isSelfReady
                            ? null
                            : () => _showDeckPicker(context, ref, room),
                        onShowDeckCheck: checkDeck,
                        child: RoomBanlist(
                          hash: room.roomOptions?.lfTableHash ?? 0,
                          builder: (table, status, retry) => RoomInfoCard(
                            room: room,
                            lfTable: table,
                            downloadStatus: room.roomOptions == null
                                ? null
                                : status,
                            onDownload: room.roomOptions == null ? null : retry,
                            onOpenBanlist: table == null
                                ? null
                                : () => _openBanlist(table),
                            onShowDeckCheck: checkDeck,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const Divider(color: duelBtnLine, height: 1),
                  SizedBox(
                    height: layout.barHeight + 6,
                    child: RoomActions(
                      room: room,
                      utilities: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const DuelRecordingToggle(scale: .8),
                          SpectatorStackIcon(
                            count: room.observerCount,
                            onTap: () => _openSpectators(room),
                          ),
                        ],
                      ),
                      stage: stage,
                      pending: _pending,
                      isAiRoom: widget.isAiRoom,
                      onOpenChat: () => showRoomChat(context),
                      onCallAi: _openAiPicker,
                      onBecomeObserver: notifier.becomeObserver,
                      onToggleReady: _toggleReady,
                      onBecomeDuelist: notifier.becomeDuelist,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

Future<void> _showDeckPicker(
  BuildContext context,
  WidgetRef ref,
  DuelRoomState room,
) async {
  final notifier = ref.read(duelRoomProvider.notifier);
  await showDialog<void>(
    context: context,
    builder: (ctx) => RoomDialog(
      title: const Text(
        '出战卡组',
        style: TextStyle(fontSize: 14, color: duelTextColor),
      ),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final d in room.availableDecks)
              InkWell(
                onTap: () async {
                  Navigator.of(ctx).pop();
                  final result = await notifier.selectDeck(d.deckName);
                  if (context.mounted && result.error != null) {
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(SnackBar(content: Text(result.error!)));
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(
                    d.deckName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      color: d.deckName == room.selectedDeckName
                          ? duelCyan
                          : duelTextColor,
                    ),
                  ),
                ),
              ),
            if (room.availableDecks.isEmpty)
              Text('暂无可用卡组', style: TextStyle(fontSize: 10, color: duelFaint)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.of(ctx).pop();
            _onEditDeck(context, ref);
          },
          child: const Text('编辑卡组'),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('关闭'),
        ),
      ],
    ),
  );
}
