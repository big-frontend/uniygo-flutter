import 'dart:math' as math;
import 'package:biz/duel/chat/duel_chat_provider.dart';
import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/duel/field/duel_log_provider.dart';
import 'package:biz/duel/field/select_provider.dart';
import 'package:biz/duel/states/chain_response_mode.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'tools_theme.dart';
import 'duel_chat_drawer.dart';
import 'duel_log_drawer.dart';

enum _Panel { log, chat }

extension on ChainResponseMode {
  String get title => switch (this) {
    ChainResponseMode.always => '每次询问',
    ChainResponseMode.smart => '智能响应',
    ChainResponseMode.off => '不响应',
  };
  String get description => switch (this) {
    ChainResponseMode.always => '每次有可选连锁时都询问',
    ChainResponseMode.smart => '跳过接在自己效果后的普通可选连锁',
    ChainResponseMode.off => '自动放弃所有可选连锁',
  };
}

class DuelRoomTools extends ConsumerStatefulWidget {
  const DuelRoomTools({
    super.key,
    required this.playing,
    required this.replay,
    required this.duelist,
    required this.onSettings,
    this.top,
  });
  final VoidCallback onSettings;
  final double? top;
  final bool playing, replay, duelist;
  @override
  ConsumerState<DuelRoomTools> createState() => _DuelRoomToolsState();
}

class _DuelRoomToolsState extends ConsumerState<DuelRoomTools> {
  _Panel? panel;
  final draft = TextEditingController();
  int unseen = 0;
  bool expanded = false;
  @override
  void dispose() {
    draft.dispose();
    super.dispose();
  }

  void open(_Panel? next) {
    setState(() {
      expanded = false;
      panel = next;
      if (next == _Panel.chat) unseen = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(duelChatProvider.select((s) => s.messages), (before, after) {
      if (panel != _Panel.chat &&
          after.isNotEmpty &&
          before?.lastOrNull != after.last) {
        setState(() => unseen++);
      }
    });
    final canPlay = widget.playing && widget.duelist && !widget.replay;
    final mode = canPlay
        ? ref.watch(selectProvider.select((s) => s.chainResponseMode))
        : null;
    final chat = panel == _Panel.chat;
    final compact =
        widget.top == null &&
        MediaQuery.sizeOf(context).width -
                MediaQuery.paddingOf(context).horizontal <
            780;
    return Stack(
      children: [
        if (panel == null)
          Positioned(
            right: 8,
            top: widget.top,
            bottom: widget.top == null ? 8 : null,
            child: SafeArea(
              child: Material(
                color: ToolsTheme.panelGlass,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: ToolsTheme.panelBorder),
                ),
                child: compact && !expanded
                    ? IconButton(
                        tooltip: '决斗工具',
                        onPressed: () => setState(() => expanded = true),
                        icon: Badge.count(
                          count: unseen,
                          isLabelVisible: unseen > 0,
                          child: Icon(
                            Icons.menu_rounded,
                            color: mode == ChainResponseMode.off
                                ? ToolsTheme.rose
                                : ToolsTheme.gold,
                          ),
                        ),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (mode != null)
                            PopupMenuButton<ChainResponseMode>(
                              tooltip: '连锁响应',
                              color: ToolsTheme.panel,
                              initialValue: mode,
                              onSelected: (value) => ref
                                  .read(selectProvider.notifier)
                                  .setChainResponseMode(value),
                              itemBuilder: (_) => [
                                const PopupMenuItem(
                                  enabled: false,
                                  child: Text(
                                    '连锁响应 · 从下一次生效\n强制连锁始终询问',
                                    style: TextStyle(
                                      color: ToolsTheme.gold,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                for (final option in ChainResponseMode.values)
                                  PopupMenuItem(
                                    value: option,
                                    height: 66,
                                    child: Row(
                                      children: [
                                        Icon(
                                          option == mode
                                              ? Icons.check_circle
                                              : Icons.circle_outlined,
                                          size: 18,
                                          color: option == mode
                                              ? ToolsTheme.aqua
                                              : ToolsTheme.textMuted,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                option.title,
                                                style: const TextStyle(
                                                  color: ToolsTheme.ivory,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                              Text(
                                                option.description,
                                                style: const TextStyle(
                                                  color:
                                                      ToolsTheme.textSecondary,
                                                  fontSize: 12,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      mode == ChainResponseMode.off
                                          ? Icons.link_off
                                          : Icons.link,
                                      color: mode == ChainResponseMode.off
                                          ? ToolsTheme.rose
                                          : ToolsTheme.aqua,
                                      size: 18,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      mode.title,
                                      style: const TextStyle(
                                        color: ToolsTheme.ivory,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (compact)
                                IconButton(
                                  tooltip: '收起工具',
                                  onPressed: () =>
                                      setState(() => expanded = false),
                                  icon: const Icon(
                                    Icons.close,
                                    color: ToolsTheme.ivory,
                                  ),
                                ),
                              if (canPlay)
                                const Tooltip(
                                  message: '自动托管 · 暂未开放',
                                  child: IconButton(
                                    onPressed: null,
                                    disabledColor: ToolsTheme.textMuted,
                                    icon: Icon(Icons.smart_toy_outlined),
                                  ),
                                ),
                              if (widget.playing)
                                IconButton(
                                  tooltip: '设置',
                                  onPressed: widget.onSettings,
                                  icon: const Icon(
                                    Icons.settings_outlined,
                                    color: ToolsTheme.gold,
                                  ),
                                ),
                              IconButton(
                                key: const ValueKey('duel-log-button'),
                                tooltip: '决斗日志',
                                onPressed: () => open(_Panel.log),
                                icon: const Icon(
                                  Icons.history_edu,
                                  color: ToolsTheme.gold,
                                ),
                              ),
                              if (!widget.replay)
                                IconButton(
                                  tooltip: '聊天',
                                  onPressed: () => open(_Panel.chat),
                                  icon: Badge.count(
                                    count: unseen,
                                    isLabelVisible: unseen > 0,
                                    child: const Icon(
                                      Icons.forum_outlined,
                                      color: ToolsTheme.gold,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
              ),
            ),
          ),
        if (panel != null)
          Positioned(
            top: 0,
            bottom: widget.top != null && chat
                ? MediaQuery.viewInsetsOf(context).bottom
                : 0,
            right: 0,
            width: math.min(368, MediaQuery.sizeOf(context).width * .88),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 1, end: 0),
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              builder: (_, x, child) => FractionalTranslation(
                translation: Offset(x, 0),
                child: child,
              ),
              child: Material(
                color: ToolsTheme.panelGlass,
                textStyle: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: Colors.white),
                elevation: 14,
                child: SafeArea(
                  left: false,
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(left: 14),
                        child: Row(
                          children: [
                            Icon(
                              chat ? Icons.forum_outlined : Icons.history_edu,
                              color: ToolsTheme.gold,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                chat ? '房间聊天' : '决斗日志',
                                style: ToolsTheme.display.copyWith(
                                  fontSize: 17,
                                ),
                              ),
                            ),
                            if (!widget.replay)
                              IconButton(
                                tooltip: chat ? '决斗日志' : '聊天',
                                onPressed: () =>
                                    open(chat ? _Panel.log : _Panel.chat),
                                icon: Badge.count(
                                  count: unseen,
                                  isLabelVisible: !chat && unseen > 0,
                                  child: Icon(
                                    chat
                                        ? Icons.history_edu
                                        : Icons.forum_outlined,
                                    color: ToolsTheme.gold,
                                  ),
                                ),
                              ),
                            IconButton(
                              tooltip: '关闭',
                              onPressed: () => open(null),
                              icon: const Icon(
                                Icons.close,
                                color: ToolsTheme.ivory,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Divider(height: 1, color: ToolsTheme.brass),
                      Expanded(
                        child: chat
                            ? DuelChatDrawer(
                                messages: ref.watch(duelChatProvider).messages,
                                draft: draft,
                                onSend: ref
                                    .read(duelChatProvider.notifier)
                                    .sendChat,
                              )
                            : DuelLogDrawer(
                                entries: ref.watch(
                                  duelLogProvider.select((s) => s.entries),
                                ),
                                duelist: widget.duelist,
                                myController: ref.watch(
                                  duelBoardProvider.select(
                                    (s) => s.myController,
                                  ),
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
