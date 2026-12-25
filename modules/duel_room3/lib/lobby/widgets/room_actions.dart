/// 等待室底栏操作（设计稿 05a：聊天 / 转为观战 / 开始决斗 / 准备）。
library;

import 'package:biz/duel/states/duel_room_state.dart';
import 'package:duelink/duelink.dart' hide CardInfo, ConnectionState;
import 'package:flutter/material.dart';

import '../../theme/duel_style.dart';

/// 等待室底栏操作（纯展示组件）。
///
/// 房间状态与全部动作由调用方（lobby_page.dart）注入：本组件不 import
/// riverpod，也不持有 chat_sheet 的弹层桥接逻辑。
class RoomActions extends StatelessWidget {
  const RoomActions({
    super.key,
    required this.room,
    required this.stage,
    required this.onOpenChat,
    required this.onCallAi,
    required this.onBecomeObserver,
    required this.onToggleReady,
    required this.onBecomeDuelist,
    this.isAiRoom = false,
    this.pending = false,
  });

  final DuelRoomState room;
  final RoomStage stage;

  /// 人机房间：多一个「呼叫 AI」按钮，往聊天室发 /ai 让 AI 入座。
  final bool isAiRoom, pending;

  /// 打开聊天弹层（showRoomChat）。
  final VoidCallback onOpenChat;

  /// 呼叫 AI：往聊天室发 /ai（duelChatProvider.sendChat）。
  final VoidCallback onCallAi;

  /// 转为观战（duelRoomProvider.becomeObserver）。
  final VoidCallback onBecomeObserver;

  /// 准备 / 取消准备（duelRoomProvider.toggleReady）。
  final VoidCallback onToggleReady;

  /// 转为决斗者（duelRoomProvider.becomeDuelist）。
  final VoidCallback onBecomeDuelist;

  @override
  Widget build(BuildContext context) {
    final inLobby = stage is RoomInLobby || stage is RoomJoined;
    final duelist = room.selfType.isDuelist;
    return LayoutBuilder(
      builder: (context, box) {
        final compact = box.maxWidth < 540;
        Widget button(
          String key,
          String label,
          VoidCallback? action, {
          bool primary = false,
        }) {
          final widget = Padding(
            padding: EdgeInsets.only(left: compact ? 4 : 8),
            child: FilledButton(
              key: ValueKey('waiting-$key'),
              style: FilledButton.styleFrom(
                minimumSize: Size(
                  compact
                      ? 0
                      : primary
                      ? 112
                      : 80,
                  44,
                ),
                padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 12),
                shape: BeveledRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                backgroundColor: primary ? duelGold : duelLine,
                foregroundColor: primary ? duelInk : duelTextColor,
              ),
              onPressed: action,
              child: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
            ),
          );
          return compact ? Expanded(child: widget) : widget;
        }

        return Row(
          children: [
            IconButton(
              key: const ValueKey('waiting-chat'),
              tooltip: '聊天',
              onPressed: onOpenChat,
              icon: const Icon(Icons.chat_bubble_outline, color: duelCyan),
            ),
            if (!compact) const Spacer(),
            if (inLobby && isAiRoom) button('call-ai', '呼叫 AI', onCallAi),
            if (inLobby && duelist) ...[
              button(
                'become-observer',
                '转为观战',
                pending ? null : onBecomeObserver,
              ),
              button(
                'ready',
                pending
                    ? '校验中…'
                    : room.isSelfReady
                    ? '取消准备'
                    : '准备',
                pending ? null : onToggleReady,
                primary: true,
              ),
            ] else if (inLobby) ...[
              const Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('无需准备', style: TextStyle(color: duelMuted)),
                ),
              ),
              button('become-duelist', '转为决斗者', onBecomeDuelist, primary: true),
            ],
          ],
        );
      },
    );
  }
}
