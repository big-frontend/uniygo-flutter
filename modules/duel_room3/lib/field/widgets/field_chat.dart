import '../../theme/hud_theme.dart';
import '../../widgets/astral_frame.dart';
import '../models/duel_stage.dart';
import 'dart:math' as math;
import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:biz/duel/chat/duel_chat_provider.dart';
import 'package:biz/duel/states/duel_chat_state.dart';

Color _color(ChatMessage m) => m.playerIndex == kSystemChatPlayer
    ? HudTheme.gold
    : m.playerIndex.isEven
    ? HudTheme.cyan
    : HudTheme.danger;

/// Layout coordinates are in viewport pixels, independent of the board zoom.
class FieldChat extends ConsumerStatefulWidget {
  const FieldChat({super.key, required this.danmaku, required this.stage});
  final bool danmaku;
  final DuelStage stage;
  @override
  ConsumerState<FieldChat> createState() => _FieldChatState();
}

class _FieldChatState extends ConsumerState<FieldChat> {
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
            option: const DanmakuOption(area: .34, duration: 14, fontSize: 19),
          ),
        ),
      );
    }
    controller = null;
    final messages = ref.watch(duelChatProvider.select((s) => s.messages));
    final stage = widget.stage;
    final (maxWidth, fraction, font) = switch (stage.profile) {
      DuelProfile.phone => (154.0, .45, 12.0),
      DuelProfile.tablet => (210.0, .5, 14.0),
      DuelProfile.desktop => (284.0, .56, 16.0),
    };
    final right = stage.life(true).right - stage.gap;
    final width = math.min(maxWidth, right - stage.gap);
    final height = math.min(
      stage.size.height * fraction,
      stage.response.top - 2 * stage.gap,
    );
    if (width <= 0 || height <= 0) return const SizedBox.shrink();
    return Positioned(
      left: right - width,
      top: stage.gap,
      width: width,
      height: height,
      child: AstralFrame(
        key: const ValueKey('field-chat-history'),
        color: HudTheme.cyan,
        cut: 12,
        padding: const EdgeInsets.all(4),
        child: messages.isEmpty
            ? Center(
                child: Text(
                  '暂无聊天消息',
                  style: TextStyle(fontSize: font, color: Colors.white54),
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
                  return Container(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    padding: const EdgeInsets.only(left: 7),
                    decoration: BoxDecoration(
                      border: Border(
                        left: BorderSide(color: _color(m), width: 2),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                m.name,
                                overflow: TextOverflow.ellipsis,
                                style: HudTheme.caption.copyWith(
                                  color: _color(m),
                                  fontSize: font - 1,
                                ),
                              ),
                            ),
                            if (width > 155)
                              Text(
                                TimeOfDay.fromDateTime(m.time).format(context),
                                style: HudTheme.caption.copyWith(
                                  fontSize: font - 3,
                                ),
                              ),
                          ],
                        ),
                        Text(
                          m.message,
                          style: HudTheme.body.copyWith(
                            fontSize: font,
                            height: 1.3,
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

class FieldChatInput extends ConsumerWidget {
  const FieldChatInput({super.key, required this.draft, required this.close});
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
      bottom: math.max(media.padding.bottom, media.viewInsets.bottom) + 8,
      left: media.padding.left + 8,
      right: media.padding.right + 8,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Material(
            color: const Color(0xf0112030),
            shape: const BeveledRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(12)),
              side: BorderSide(color: HudTheme.cyan),
            ),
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
                  icon: const Icon(Icons.send_outlined, color: HudTheme.cyan),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
