import 'dart:async';
import 'dart:developer' as developer;
import 'dart:math' as math;

import 'package:biz/service_singleton.dart';
import 'package:biz/widgets/card_detail_inspector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:resource_data/card_info.dart';
import 'package:resource_data/deck_info.dart';
import 'package:resource_deck_mdpro3/services/deck_api_client.dart';

import '../deck_theme.dart';
import '../editor/editor_rules.dart' show DeckZone;
import 'deck_overview_layout.dart';
import '../deck_square/deck_card_grid.dart';
import '../my_decks/my_decks_controller.dart';

/// 卡组详情：构成、统计、复制 YDK 与保存到本地；市场卡组支持点赞。
class DeckDetailDialog extends ConsumerStatefulWidget {
  const DeckDetailDialog({
    super.key,
    required this.deckId,
    this.initialDeck,
    this.api,
  }) : _isLocal = false,
       readOnlyLabel = null;

  /// 本地卡组直接展示卡表，不请求市场接口。
  DeckDetailDialog.local({
    super.key,
    required DeckInfo deck,
    this.readOnlyLabel,
  }) : deckId = '',
       initialDeck = MdPro3DeckInfo(
         deckId: '',
         name: deck.deckName,
         mainDeck: deck.mainDeck,
         extraDeck: deck.extraDeck,
         sideDeck: deck.sideDeck,
       ),
       api = null,
       _isLocal = true;

  final String deckId;
  final bool _isLocal;

  /// 本地只读卡组的来源说明，默认「内置卡组 · 只读」。
  final String? readOnlyLabel;

  /// 已有详情时可直接展示（也让纯 UI widget test 不依赖网络）。
  final MdPro3DeckInfo? initialDeck;
  final DeckApiClient? api;

  @override
  ConsumerState<DeckDetailDialog> createState() => _DeckDetailPageState();
}

class _DeckDetailPageState extends ConsumerState<DeckDetailDialog> {
  late final DeckApiClient _api = widget.api ?? DeckApiClient();
  MdPro3DeckInfo? _deck;
  String? _error;
  int? _selectedCode;
  bool _liked = false;
  bool _copying = false;

  @override
  void initState() {
    super.initState();
    _deck = widget.initialDeck;
    if (_deck == null) {
      _load();
    } else {
      unawaited(_warmCards(_deck!));
    }
  }

  Future<void> _warmCards(MdPro3DeckInfo deck) async {
    if (deck.allCodes.isEmpty) return;
    final data = ServiceSingleton.instance.dataService;
    await Future.wait(
      deck.allCodes.map((code) async {
        try {
          await data.getCard(code);
        } catch (error, stack) {
          developer.log('卡片信息加载失败：$code', error: error, stackTrace: stack);
        }
      }),
    );
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    try {
      final deck = await _api.fetchDeckDetail(widget.deckId);
      if (mounted) {
        setState(() => _deck = deck);
        unawaited(_warmCards(deck));
      }
    } catch (error) {
      if (mounted) setState(() => _error = '加载失败：$error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final deck = _deck;
    return Scaffold(
      backgroundColor: DeckCenterTheme.background,
      body: DeckDesignCanvas(
        child: Material(
          color: DeckCenterTheme.background,
          child: _error != null
              ? _ErrorView(message: _error!, onRetry: _retry)
              : deck == null
              ? const Center(
                  child: CircularProgressIndicator(color: DeckCenterTheme.cyan),
                )
              : _buildDetail(deck),
        ),
      ),
    );
  }

  void _retry() {
    setState(() => _error = null);
    _load();
  }

  Widget _buildDetail(MdPro3DeckInfo deck) {
    final stats = _computeStats(deck);
    return LayoutBuilder(
      builder: (context, bounds) {
        final layout = DeckLayout(bounds);
        final compact = layout.short;
        final inspector = layout.showInspector;
        final selected = inspector
            ? _selectedCode ?? deck.allCodes.firstOrNull
            : null;
        final inspectorWidth = inspector
            ? (bounds.maxWidth * .26).clamp(280.0, 440.0)
            : 0.0;
        final content = Padding(
          padding: EdgeInsets.fromLTRB(
            layout.inset,
            compact ? 2 : 12,
            layout.inset,
            compact ? 4 : 12,
          ),
          child: CustomScrollView(
            primary: false,
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _DetailHeader(
                      deck: deck,
                      label: widget._isLocal
                          ? widget.readOnlyLabel ?? '内置卡组 · 只读'
                          : '贡献者  ${deck.contributor}',
                      liked: _liked,
                      copying: _copying,
                      onBack: () => Navigator.of(context).maybePop(),
                      onLike: widget._isLocal ? null : _like,
                      onExport: _exportYdk,
                      onSave: _copying ? null : _useDeck,
                    ),
                    SizedBox(height: compact ? 4 : 12),
                    Container(
                      key: const Key('deck-detail-stats'),
                      padding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: compact ? 7 : 14,
                      ),
                      decoration: DeckCenterTheme.panelDecoration(),
                      child: Wrap(
                        spacing: 20,
                        runSpacing: 6,
                        children: [
                          for (final item in [
                            ('怪兽', stats.monster, DeckCenterTheme.gold),
                            ('魔法', stats.spell, DeckCenterTheme.cyan),
                            ('陷阱', stats.trap, DeckCenterTheme.danger),
                          ])
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.diamond_rounded,
                                  size: 12,
                                  color: item.$3,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '${item.$1}  ${item.$2}',
                                  style: DeckCenterTheme.textStyle(13),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              // 以标题和统计栏排版后的剩余高度为准，避免按固定高度估算。
              SliverLayoutBuilder(
                builder: (context, constraints) {
                  final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
                  return SliverToBoxAdapter(
                    child: SizedBox(
                      height: math.max(
                        DeckOverviewLayout.minimumDetailHeight(scale),
                        constraints.viewportMainAxisExtent -
                            constraints.precedingScrollExtent,
                      ),
                      child: DeckDetailZones(
                        deck: deck,
                        selectedCode: selected,
                        onCardTap: inspector
                            ? (code) => setState(() => _selectedCode = code)
                            : _showCardInfo,
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        );
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: content),
            if (inspector)
              SizedBox(
                key: const Key('deck-detail-inspector'),
                width: inspectorWidth,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(0, 16, layout.inset, 16),
                  child: selected == null
                      ? Center(
                          child: Text(
                            '暂无卡片',
                            style: DeckCenterTheme.textStyle(
                              14,
                              color: DeckCenterTheme.muted,
                            ),
                          ),
                        )
                      : CardDetailInspector(
                          key: ValueKey(selected),
                          code: selected,
                          info: ServiceSingleton.instance.dataService
                              .getCardCached(selected),
                          maxCardWidth: (bounds.maxHeight * .24).clamp(
                            135.0,
                            236.0,
                          ),
                        ),
                ),
              ),
          ],
        );
      },
    );
  }

  ({int monster, int spell, int trap}) _computeStats(MdPro3DeckInfo deck) {
    var monster = 0, spell = 0, trap = 0;
    if (deck.mainDeck.isEmpty) return (monster: 0, spell: 0, trap: 0);
    final data = ServiceSingleton.instance.dataService;
    for (final card in deck.mainDeck) {
      final CardInfo? info = data.getCardCached(card.code);
      if (info == null) continue;
      if (info.isSpell) {
        spell += card.count;
      } else if (info.isTrap) {
        trap += card.count;
      } else {
        monster += card.count;
      }
    }
    return (monster: monster, spell: spell, trap: trap);
  }

  Future<void> _showCardInfo(int code) async {
    final data = ServiceSingleton.instance.dataService;
    final CardInfo? info;
    try {
      info = data.getCardCached(code) ?? await data.getCard(code);
    } catch (_) {
      return;
    }
    if (info == null || !mounted) return;
    final card = info;
    showDialog<void>(
      useSafeArea: false,
      context: context,
      barrierColor: Colors.black54,
      builder: (dialogContext) {
        final screen = MediaQuery.sizeOf(dialogContext);
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(16),
          child: SizedBox(
            width: math.min(screen.width - 32, 460),
            height: math.min(screen.height - 32, 600),
            child: CardDetailInspector(
              code: card.code,
              info: card,
              onClose: () => Navigator.of(dialogContext).pop(),
            ),
          ),
        );
      },
    );
  }

  Future<void> _like() async {
    final deck = _deck;
    if (deck == null || _liked) return;
    try {
      await _api.likeDeck(deck.deckId);
      if (!mounted) return;
      setState(() => _liked = true);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('已点赞')));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('点赞失败：$error')));
      }
    }
  }

  Future<void> _useDeck() async {
    final deck = _deck;
    if (deck == null) return;
    setState(() => _copying = true);
    try {
      final local = DeckInfo(
        deckName: deck.name,
        mainDeck: deck.mainDeck,
        extraDeck: deck.extraDeck,
        sideDeck: deck.sideDeck,
      );
      final ok = await ref
          .read(myDecksControllerProvider.notifier)
          .copyToLocal(local, rename: deck.name);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(ok ? '已保存到本地' : '保存失败')));
      if (ok) {
        Navigator.of(context).pop();
      } else {
        setState(() => _copying = false);
      }
    } catch (error) {
      if (mounted) {
        setState(() => _copying = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('保存失败：$error')));
      }
    }
  }

  Future<void> _exportYdk() async {
    final deck = _deck;
    if (deck == null) return;
    final ydk = ServiceSingleton.instance.dataService.exportToYdk(
      DeckInfo(
        deckName: deck.name,
        mainDeck: deck.mainDeck,
        extraDeck: deck.extraDeck,
        sideDeck: deck.sideDeck,
      ),
    );
    await Clipboard.setData(ClipboardData(text: ydk));
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('YDK 已复制到剪贴板')));
    }
  }
}

/// 内置卡组与市场详情共用的只读卡表。
class DeckDetailZones extends StatelessWidget {
  const DeckDetailZones({
    super.key,
    required this.deck,
    required this.onCardTap,
    this.selectedCode,
  });

  final MdPro3DeckInfo deck;
  final ValueChanged<int> onCardTap;
  final int? selectedCode;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final plan = DeckOverviewLayout.forCounts(
        bounds.biggest,
        MediaQuery.textScalerOf(context).scale(14) / 14,
        mainCards: deck.mainDeck.length,
        extraCards: deck.extraDeck.length,
        sideCards: deck.sideDeck.length,
        readOnly: true,
      );

      return plan.arrange((zone) {
        final padding = plan.gridPadding(zone);
        final (title, cards, count, color) = switch (zone) {
          DeckZone.main => (
            '主卡组',
            deck.mainDeck,
            deck.mainCount,
            DeckCenterTheme.cyan,
          ),
          DeckZone.extra => (
            '额外卡组',
            deck.extraDeck,
            deck.extraCount,
            DeckCenterTheme.body,
          ),
          DeckZone.side => (
            '副卡组',
            deck.sideDeck,
            deck.sideCount,
            DeckCenterTheme.gold,
          ),
        };
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              alignment: Alignment.centerLeft,
              height: plan.headerHeight,
              padding: EdgeInsets.symmetric(horizontal: plan.inset),
              color: DeckCenterTheme.panel,
              child: Text(
                '$title  $count',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: DeckCenterTheme.textStyle(
                  bounds.maxHeight < 480 ? 13 : 15,
                  color: color,
                  weight: FontWeight.w700,
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                  left: padding.left,
                  right: padding.right,
                ),
                child: DeckCardGrid(
                  key: Key('deck-detail-${zone.name}-grid'),
                  cards: cards,
                  cardWidth: plan.cardWidth(zone),
                  gap: plan.gap,
                  padding: EdgeInsets.symmetric(vertical: padding.top),
                  selectedCode: selectedCode,
                  onCardTap: onCardTap,
                ),
              ),
            ),
          ],
        );
      });
    },
  );
}

class _DetailHeader extends StatelessWidget {
  const _DetailHeader({
    required this.deck,
    required this.label,
    required this.liked,
    required this.copying,
    required this.onBack,
    required this.onLike,
    required this.onExport,
    required this.onSave,
  });

  final MdPro3DeckInfo deck;
  final String label;
  final bool liked;
  final bool copying;
  final VoidCallback onBack;
  final VoidCallback? onLike;
  final VoidCallback onExport;
  final VoidCallback? onSave;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final title = Row(
        children: [
          IconButton(
            key: const Key('deck-detail-back'),
            tooltip: '返回',
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  deck.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: DeckCenterTheme.textStyle(18, weight: FontWeight.w700),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: DeckCenterTheme.textStyle(
                    12,
                    color: DeckCenterTheme.muted,
                  ),
                ),
              ],
            ),
          ),
          if (onLike != null && deck.rank > 0)
            Text(
              '天梯 #${deck.rank}',
              style: DeckCenterTheme.textStyle(12, color: DeckCenterTheme.gold),
            ),
        ],
      );
      final actions = Wrap(
        spacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (onLike != null)
            TextButton(
              key: const Key('deck-detail-like'),
              style: TextButton.styleFrom(
                foregroundColor: DeckCenterTheme.danger,
              ),
              onPressed: liked ? null : onLike,
              child: Text(
                '${liked ? "已赞" : "赞"} ${deck.likeCount + (liked ? 1 : 0)}',
              ),
            ),
          TextButton(
            key: const Key('deck-detail-copy-ydk'),
            onPressed: onExport,
            child: const Text('复制 YDK'),
          ),
          FilledButton(
            key: const Key('deck-detail-save-local'),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            onPressed: onSave,
            child: Text(copying ? '保存中…' : '保存到本地'),
          ),
        ],
      );
      if (bounds.maxWidth < 620 ||
          MediaQuery.textScalerOf(context).scale(14) > 18) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [title, actions],
        );
      }
      return Row(
        children: [
          Expanded(child: title),
          const SizedBox(width: 16),
          actions,
        ],
      );
    },
  );
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            message,
            style: DeckCenterTheme.textStyle(14, color: DeckCenterTheme.body),
          ),
          const SizedBox(height: 8),
          TextButton(onPressed: onRetry, child: const Text('重试')),
          TextButton(
            onPressed: () => Navigator.maybePop(context),
            child: const Text('返回'),
          ),
        ],
      ),
    ),
  );
}
