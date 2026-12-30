import 'tools_theme.dart';
import '../../duel_room_layout.dart';
import 'dart:math' as math;
import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:biz/duel/chat/duel_chat_provider.dart';
import 'package:biz/duel/states/duel_chat_state.dart';

Color _color(ChatMessage m) => m.playerIndex == kSystemChatPlayer
    ? ToolsTheme.gold
    : m.playerIndex.isEven
    ? ToolsTheme.aqua
    : ToolsTheme.rose;

/// Layout coordinates are in viewport pixels, independent of the board zoom.
class DuelChatOverlay extends ConsumerStatefulWidget {
  const DuelChatOverlay({
    super.key,
    required this.danmaku,
    this.boardLeft,
    this.bottomLimit,
  });
  final bool danmaku;
  final double? boardLeft, bottomLimit;
  @override
  ConsumerState<DuelChatOverlay> createState() => _DuelChatOverlayState();
}

class _DuelChatOverlayState extends ConsumerState<DuelChatOverlay> {
  DanmakuController<void>? controller;

  @override
  Widget build(BuildContext context) {
    if (widget.danmaku) {
      ref.listen(duelChatProvider.select((s) => s.messages), (old, next) {
        if (next.isEmpty) {
          controller?.clear();
          return;
        }
        final start = old == null || old.isEmpty
            ? 0
            : next.lastIndexOf(old.last) + 1;
        for (final m in next.skip(start)) {
          controller?.addDanmaku(
            DanmakuContentItem<void>(
              '${m.name}：${m.message}'.replaceAll(RegExp(r'[\r\n]+'), ' '),
              color: _color(m),
            ),
          );
        }
      });
      return IgnorePointer(
        child: SafeArea(
          child: DanmakuScreen<void>(
            key: const ValueKey('duel-danmaku'),
            createdController: (value) => controller = value,
            option: const DanmakuOption(area: .38, duration: 14, fontSize: 18),
          ),
        ),
      );
    }
    controller = null;
    final messages = ref.watch(duelChatProvider.select((s) => s.messages));
    final padding = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth, h = box.maxHeight;
        final (maxWidth, fraction, font) = switch (DuelViewport.forSize(
          box.biggest,
        )) {
          DuelViewport.phone => (168.0, .48, 12.0),
          DuelViewport.tablet => (224.0, .54, 14.0),
          DuelViewport.desktop => (300.0, .58, 16.0),
        };
        final right = (widget.boardLeft ?? w * .25) - 8;
        final width = math.min(maxWidth, right - padding.left - 6);
        final top = padding.top + 8;
        final height = math.min(
          h * fraction,
          (widget.bottomLimit ?? h) - top - 8,
        );
        if (width <= 0 || height <= 0) return const SizedBox.shrink();
        return Stack(
          children: [
            Positioned(
              left: right - width,
              top: top,
              width: width,
              height: height,
              child: Material(
                key: const ValueKey('duel-chat-history'),
                color: const Color(0x82071120),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: ToolsTheme.brass.withValues(alpha: .6),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: messages.isEmpty
                    ? Center(
                        child: Text(
                          '暂无聊天消息',
                          style: TextStyle(
                            fontSize: font,
                            color: Colors.white54,
                          ),
                        ),
                      )
                    : ListView.builder(
                        primary: false,
                        // Anchor the newest row at the bottom while reading top to bottom.
                        reverse: true,
                        padding: const EdgeInsets.all(8),
                        itemCount: messages.length,
                        itemBuilder: (_, index) {
                          final m = messages[messages.length - index - 1];
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text: '${m.name}：',
                                    style: TextStyle(
                                      color: _color(m),
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  TextSpan(text: m.message),
                                ],
                              ),
                              style: TextStyle(
                                color: ToolsTheme.ivory,
                                fontSize: font,
                                height: 1.4,
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class DuelChatInput extends ConsumerWidget {
  const DuelChatInput({
    super.key,
    required this.clearance,
    required this.draft,
    required this.close,
  });
  final double clearance;
  final TextEditingController draft;
  final VoidCallback close;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void send() {
      final text = draft.text.trim();
      if (text.isEmpty) return;
      ref.read(duelChatProvider.notifier).sendChat(text);
      draft.clear();
      close();
    }

    final media = MediaQuery.of(context);
    return Positioned(
      bottom:
          math.max(media.padding.bottom + clearance, media.viewInsets.bottom) +
          8,
      left: media.padding.left + 8,
      right: media.padding.right + 8,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Material(
            color: const Color(0xf0112030),
            borderRadius: BorderRadius.circular(24),
            child: TextField(
              controller: draft,
              autofocus: true,
              style: const TextStyle(color: Colors.white),
              onTapOutside: (_) => close(),
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => send(),
              decoration: InputDecoration(
                hintText: '发送聊天…',
                hintStyle: const TextStyle(color: Colors.white60),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 14,
                ),
                suffixIcon: IconButton(
                  tooltip: '发送',
                  onPressed: send,
                  icon: const Icon(Icons.send_rounded, color: ToolsTheme.gold),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
