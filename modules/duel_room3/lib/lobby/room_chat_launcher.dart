/// 房间聊天弹层的打开入口。
///
/// 放在 lobby/ 而不是 lobby/widgets/：它需要 `ProviderScope.containerOf`
/// 把房间级容器桥接给 ModalBottomSheet（弹层挂在根 Navigator 的 Overlay 上，
/// 脱离了房间 ProviderScope 的 widget 树）。widgets/ 目录只放纯组件，
/// 这条「容器桥接 + 订阅注入」的胶水逻辑收在这里。
library;

import 'package:biz/duel/chat/duel_chat_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'widgets/chat_sheet.dart';

/// 打开房间聊天（把房间级 ProviderScope 桥接给弹层）。
void showRoomChat(BuildContext context) {
  final container = ProviderScope.containerOf(context);
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (ctx) => UncontrolledProviderScope(
      container: container,
      // 聊天状态在弹层内订阅后以 props 注入纯组件 ChatSheet。
      child: Consumer(
        builder: (context, ref, _) => ChatSheet(
          messages: ref.watch(duelChatProvider).messages,
          onSendChat: (text) =>
              ref.read(duelChatProvider.notifier).sendChat(text),
        ),
      ),
    ),
  );
}
