import 'dart:async';

import 'package:flutter/material.dart';
import 'package:resource_data/card_info.dart';

import '../../widgets/card_detail_inspector.dart';
import '../../widgets/card_image.dart';
import 'ai_bots.dart';

const _kPanel = Color(0xFF09131F);
const _kPanelHigh = Color(0xFF0E1D2F);
const _kBorder = Color(0xFF183047);
const _kAccent = Color(0xFF37E2FF);
const _kGold = Color(0xFFFFD75A);
const _kTextPrimary = Color(0xFFEAF2FF);
const _kTextSecondary = Color(0xFF8A93A8);

/// 卡牌资料加载器（线上接 dataService.getCard，测试可注入假实现）。
typedef AiCardLoader = Future<CardInfo?> Function(int code);

/// AI 卡组选择结果：`deck == null` 表示随机 AI，非空为 WindBot 卡组标识。
typedef AiDeckSelection = ({String? deck, AiBotInfo? bot});

/// 打开等待室 AI 卡组选择器。
///
/// 返回 null 表示取消；`deck == null` 表示随机 AI（`/ai`）；
/// 否则为指定 WindBot 卡组（`/ai <deck>`）。
Future<AiDeckSelection?> showAiDeckPicker(
  BuildContext context, {
  required List<AiBotInfo> bots,
  AiCardLoader? cardLoader,
}) {
  return showDialog<AiDeckSelection>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => AiDeckPickerDialog(bots: bots, cardLoader: cardLoader),
  );
}

/// 等待室 AI 卡组选择弹窗：搜索、随机 AI、查看卡组、选择指定 AI。
class AiDeckPickerDialog extends StatefulWidget {
  const AiDeckPickerDialog({super.key, required this.bots, this.cardLoader});

  final List<AiBotInfo> bots;
  final AiCardLoader? cardLoader;

  @override
  State<AiDeckPickerDialog> createState() => _AiDeckPickerDialogState();
}

class _AiDeckPickerDialogState extends State<AiDeckPickerDialog> {
  final _search = TextEditingController();
  String _keyword = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<AiBotInfo> get _filtered {
    final term = _keyword.trim().toLowerCase();
    if (term.isEmpty) return widget.bots;
    return widget.bots
        .where(
          (bot) =>
              bot.label.toLowerCase().contains(term) ||
              bot.name.toLowerCase().contains(term) ||
              bot.deck.toLowerCase().contains(term),
        )
        .toList(growable: false);
  }

  void _pick(AiBotInfo bot) {
    Navigator.of(context).pop<AiDeckSelection>((deck: bot.deck, bot: bot));
  }

  void _pickRandom() {
    Navigator.of(context).pop<AiDeckSelection>((deck: null, bot: null));
  }

  Future<void> _view(AiBotInfo bot) async {
    final picked = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => AiDeckPreviewDialog(
        bot: bot,
        cardLoader: widget.cardLoader,
        onCall: () => Navigator.of(ctx).pop(true),
      ),
    );
    if (!mounted || picked != true) return;
    _pick(bot);
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filtered;
    final screen = MediaQuery.sizeOf(context);
    final height = (screen.height * 0.78).clamp(280.0, 640.0);
    return Dialog(
      key: const ValueKey('ai-deck-picker'),
      backgroundColor: _kPanel,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: _kBorder),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 660),
        child: SizedBox(
          height: height,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 8, 8),
                child: Row(
                  children: [
                    const Icon(Icons.smart_toy_outlined, color: _kAccent),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        '选择 AI 卡组',
                        style: TextStyle(
                          color: _kTextPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('ai-picker-close'),
                      tooltip: '关闭',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close, color: _kTextSecondary),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const ValueKey('ai-picker-search'),
                        controller: _search,
                        style: const TextStyle(
                          color: _kTextPrimary,
                          fontSize: 14,
                        ),
                        decoration: InputDecoration(
                          hintText: '搜索角色 / 卡组 / 标识',
                          hintStyle: const TextStyle(color: _kTextSecondary),
                          prefixIcon: const Icon(
                            Icons.search,
                            color: _kTextSecondary,
                            size: 20,
                          ),
                          isDense: true,
                          filled: true,
                          fillColor: _kPanelHigh,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(color: _kBorder),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(color: _kBorder),
                          ),
                        ),
                        onChanged: (value) => setState(() => _keyword = value),
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton.icon(
                      key: const ValueKey('ai-picker-random'),
                      onPressed: _pickRandom,
                      icon: const Icon(Icons.shuffle, size: 16),
                      label: const Text('随机 AI'),
                      style: FilledButton.styleFrom(
                        backgroundColor: _kGold,
                        foregroundColor: Colors.black87,
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(color: _kBorder, height: 1),
              Expanded(
                child: filtered.isEmpty
                    ? const Center(
                        child: Text(
                          '没有匹配的 AI 卡组',
                          style: TextStyle(color: _kTextSecondary),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) =>
                            const Divider(color: _kBorder, height: 1),
                        itemBuilder: (context, index) =>
                            _botRow(filtered[index]),
                      ),
              ),
              const Divider(color: _kBorder, height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 8,
                ),
                child: Text(
                  '共 ${widget.bots.length} 个 AI 可挑选；选择后若房间已有 AI，会先移除再呼叫新卡组。',
                  style: const TextStyle(
                    color: _kTextSecondary,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _botRow(AiBotInfo bot) {
    return InkWell(
      key: ValueKey('ai-bot-${bot.deck}'),
      onTap: () => _pick(bot),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: _kPanelHigh,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _kBorder),
              ),
              child: const Icon(Icons.style_outlined, color: _kAccent, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    bot.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: _kTextPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${bot.name} · ${bot.deck} · 主 ${bot.main.length} / 额外 ${bot.extra.length}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: _kTextSecondary,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            TextButton.icon(
              key: ValueKey('ai-bot-view-${bot.deck}'),
              onPressed: () => _view(bot),
              icon: const Icon(Icons.visibility_outlined, size: 16),
              label: const Text('查看'),
              style: TextButton.styleFrom(foregroundColor: _kAccent),
            ),
            const SizedBox(width: 4),
            FilledButton(
              key: ValueKey('ai-bot-call-${bot.deck}'),
              onPressed: () => _pick(bot),
              style: FilledButton.styleFrom(
                backgroundColor: _kPanelHigh,
                foregroundColor: _kGold,
                side: const BorderSide(color: _kBorder),
              ),
              child: const Text('呼叫'),
            ),
          ],
        ),
      ),
    );
  }
}

/// AI 卡组预览弹窗：按主 / 额外 / 副卡组查看卡图、卡名与投入张数。
class AiDeckPreviewDialog extends StatefulWidget {
  const AiDeckPreviewDialog({
    super.key,
    required this.bot,
    this.cardLoader,
    this.onCall,
  });

  final AiBotInfo bot;
  final AiCardLoader? cardLoader;

  /// 底部「呼叫该 AI」回调；为 null 时仅展示卡组（不显示呼叫按钮）。
  final VoidCallback? onCall;

  @override
  State<AiDeckPreviewDialog> createState() => _AiDeckPreviewDialogState();
}

class _AiDeckPreviewDialogState extends State<AiDeckPreviewDialog> {
  int _zone = 0;
  final Map<int, CardInfo?> _cards = {};
  bool _loading = false;

  List<int> _zoneCodes(int zone) => switch (zone) {
    0 => widget.bot.main,
    1 => widget.bot.extra,
    _ => widget.bot.side,
  };

  @override
  void initState() {
    super.initState();
    unawaited(_warmCards());
  }

  Future<void> _warmCards() async {
    final loader = widget.cardLoader;
    if (loader == null) return;
    final codes = {
      ...widget.bot.main,
      ...widget.bot.extra,
      ...widget.bot.side,
    };
    if (codes.isEmpty) return;
    setState(() => _loading = true);
    await Future.wait(
      codes.map((code) async {
        try {
          _cards[code] = await loader(code);
        } catch (_) {
          _cards[code] = null;
        }
      }),
    );
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _showCard(int code) async {
    final info = _cards[code];
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => Dialog(
        backgroundColor: _kPanel,
        insetPadding: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: _kBorder),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360, maxHeight: 560),
          child: CardDetailInspector(
            code: code,
            info: info,
            onClose: () => Navigator.of(ctx).pop(),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bot = widget.bot;
    final screen = MediaQuery.sizeOf(context);
    final height = (screen.height * 0.84).clamp(320.0, 720.0);
    return Dialog(
      key: const ValueKey('ai-deck-preview'),
      backgroundColor: _kPanel,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: _kBorder),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: SizedBox(
          height: height,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 8, 8),
                child: Row(
                  children: [
                    const Icon(Icons.style_outlined, color: _kGold),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            bot.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _kTextPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            '${bot.name} · ${bot.deck}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _kTextSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('ai-preview-close-x'),
                      tooltip: '关闭',
                      onPressed: () => Navigator.of(context).pop(false),
                      icon: const Icon(Icons.close, color: _kTextSecondary),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _zoneChip(0, '主卡', bot.main.length),
                    _zoneChip(1, '额外', bot.extra.length),
                    _zoneChip(2, '副卡', bot.side.length),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              const Divider(color: _kBorder, height: 1),
              Expanded(child: _zoneContent()),
              const Divider(color: _kBorder, height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    if (_loading)
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    if (_loading)
                      const SizedBox(width: 8),
                    if (_loading)
                      const Text(
                        '加载卡牌资料…',
                        style: TextStyle(color: _kTextSecondary, fontSize: 12),
                      ),
                    const Spacer(),
                    TextButton(
                      key: const ValueKey('ai-preview-close'),
                      onPressed: () => Navigator.of(context).pop(false),
                      child: const Text('关闭'),
                    ),
                    if (widget.onCall != null) ...[
                      const SizedBox(width: 8),
                      FilledButton(
                        key: const ValueKey('ai-preview-call'),
                        onPressed: widget.onCall,
                        style: FilledButton.styleFrom(
                          backgroundColor: _kGold,
                          foregroundColor: Colors.black87,
                        ),
                        child: const Text('呼叫该 AI'),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _zoneChip(int zone, String label, int count) {
    final selected = _zone == zone;
    return ChoiceChip(
      key: ValueKey('ai-preview-zone-$zone'),
      selected: selected,
      onSelected: (_) => setState(() => _zone = zone),
      label: Text('$label $count'),
      selectedColor: _kAccent.withAlpha(46),
      backgroundColor: _kPanelHigh,
      side: BorderSide(color: selected ? _kAccent : _kBorder),
      labelStyle: TextStyle(
        color: selected ? _kAccent : _kTextPrimary,
        fontSize: 12,
      ),
      showCheckmark: false,
    );
  }

  Widget _zoneContent() {
    final grouped = AiBotInfo.groupCodes(_zoneCodes(_zone));
    if (grouped.isEmpty) {
      return const Center(
        child: Text('该卡组没有此区域卡牌', style: TextStyle(color: _kTextSecondary)),
      );
    }
    return LayoutBuilder(
      builder: (context, box) {
        final columns = box.maxWidth >= 680
            ? 6
            : box.maxWidth >= 500
            ? 5
            : box.maxWidth >= 340
            ? 4
            : 3;
        return GridView.builder(
          padding: const EdgeInsets.all(14),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisSpacing: 12,
            crossAxisSpacing: 10,
            childAspectRatio: 0.58,
          ),
          itemCount: grouped.length,
          itemBuilder: (context, index) => _cardTile(
            grouped[index].code,
            grouped[index].count,
          ),
        );
      },
    );
  }

  Widget _cardTile(int code, int count) {
    final name = _cards[code]?.name ?? '#$code';
    return InkWell(
      key: ValueKey('ai-preview-card-$code'),
      onTap: () => _showCard(code),
      borderRadius: BorderRadius.circular(6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                CardImage(code: code, fit: BoxFit.contain),
                if (count > 1)
                  Positioned(
                    right: 2,
                    top: 2,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black87,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: _kGold),
                      ),
                      child: Text(
                        '×$count',
                        style: const TextStyle(
                          color: _kGold,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(color: _kTextPrimary, fontSize: 11),
          ),
        ],
      ),
    );
  }
}
