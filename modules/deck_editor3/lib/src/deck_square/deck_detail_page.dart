import 'dart:async';
import 'dart:developer' as developer;

import 'package:biz/service_singleton.dart';
import 'package:biz/widgets/card_detail_dialog.dart';
import 'package:biz/widgets/card_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:resource_data/card_info.dart';
import 'package:resource_data/deck_info.dart';
import 'package:resource_deck_mdpro3/services/deck_api_client.dart';

import '../deck_theme.dart';
import '../my_decks/my_decks_controller.dart';

/// 卡组详情：构成、统计、复制 YDK 与保存到本地；市场卡组支持点赞。
class DeckDetailPage extends ConsumerStatefulWidget {
  const DeckDetailPage({
    super.key,
    required this.deckId,
    this.initialDeck,
    this.api,
  }) : _isLocal = false;

  /// 本地卡组直接展示卡表，不请求市场接口。
  DeckDetailPage.local({super.key, required DeckInfo deck})
    : deckId = '',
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

  /// 已有详情时可直接展示（也让纯 UI widget test 不依赖网络）。
  final MdPro3DeckInfo? initialDeck;
  final DeckApiClient? api;

  @override
  ConsumerState<DeckDetailPage> createState() => _DeckDetailPageState();
}

class _DeckDetailPageState extends ConsumerState<DeckDetailPage> {
  late final DeckApiClient _api = widget.api ?? DeckApiClient();
  MdPro3DeckInfo? _deck;
  String? _error;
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
    return Stack(
      children: [
        Positioned.fill(child: ColoredBox(color: DeckCenterTheme.background)),
        _DetailHeader(
          deck: deck,
          liked: _liked,
          copying: _copying,
          onBack: () => Navigator.of(context).maybePop(),
          onLike: widget._isLocal ? null : _like,
          onExport: _exportYdk,
          onSave: _copying ? null : _useDeck,
        ),
        Positioned(
          left: 24,
          top: 58,
          width: 796,
          height: 42,
          child: Container(
            key: const Key('deck-detail-stats'),
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: DeckCenterTheme.panelDecoration(),
            child: Text(
              '主卡组 ${deck.mainCount}   ·   额外 ${deck.extraCount}   ·   '
              '副卡组 ${deck.sideCount}     怪兽 ${stats.monster}   '
              '魔法 ${stats.spell}   陷阱 ${stats.trap}',
              style: DeckCenterTheme.textStyle(8.5),
            ),
          ),
        ),
        Positioned(
          left: 24,
          top: 118,
          child: _ZoneTitle(
            label: '主卡组 ${deck.mainCount}',
            color: DeckCenterTheme.cyan,
            size: 10,
          ),
        ),
        Positioned(
          left: 24,
          top: 132,
          width: 796,
          height: 134,
          child: _DeckGrid(
            key: const Key('deck-detail-main-grid'),
            cards: deck.mainDeck,
            rows: 2,
            onCardTap: _showCardInfo,
          ),
        ),
        Positioned(
          left: 24,
          top: 280,
          child: _ZoneTitle(
            label: '额外卡组 ${deck.extraCount}',
            color: const Color(0xFFB45AFF),
            size: 9,
          ),
        ),
        Positioned(
          left: 24,
          top: 298,
          width: 382,
          height: 64,
          child: _DeckGrid(
            key: const Key('deck-detail-extra-grid'),
            cards: deck.extraDeck,
            rows: 1,
            onCardTap: _showCardInfo,
          ),
        ),
        Positioned(
          left: 430,
          top: 280,
          child: _ZoneTitle(
            label: '副卡组 ${deck.sideCount}',
            color: DeckCenterTheme.gold,
            size: 9,
          ),
        ),
        Positioned(
          left: 430,
          top: 298,
          width: 390,
          height: 64,
          child: _DeckGrid(
            key: const Key('deck-detail-side-grid'),
            cards: deck.sideDeck,
            rows: 1,
            onCardTap: _showCardInfo,
          ),
        ),
      ],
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
    CardDetailDialog.show(
      context,
      card: info,
      showAddButton: false,
      imageUrl: data.getCardImageUrl(code),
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

class _DetailHeader extends StatelessWidget {
  const _DetailHeader({
    required this.deck,
    required this.liked,
    required this.copying,
    required this.onBack,
    required this.onLike,
    required this.onExport,
    required this.onSave,
  });

  final MdPro3DeckInfo deck;
  final bool liked;
  final bool copying;
  final VoidCallback onBack;
  final VoidCallback? onLike;
  final VoidCallback onExport;
  final VoidCallback? onSave;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 48,
    child: Stack(
      children: [
        Positioned(
          left: 8,
          top: 8,
          width: 32,
          height: 32,
          child: IconButton(
            key: const Key('deck-detail-back'),
            tooltip: '返回',
            padding: EdgeInsets.zero,
            iconSize: 14,
            color: DeckCenterTheme.muted,
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back),
          ),
        ),
        Positioned(
          left: 48,
          top: 9,
          width: 180,
          child: Text(
            deck.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: DeckCenterTheme.textStyle(15, weight: FontWeight.w600),
          ),
        ),
        Positioned(
          left: 48,
          top: 33,
          width: 180,
          child: Text(
            onLike == null ? '内置卡组 · 只读' : '贡献者  ${deck.contributor}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: DeckCenterTheme.textStyle(7.5, color: DeckCenterTheme.muted),
          ),
        ),
        if (onLike != null)
          Positioned(
            left: 250,
            top: 18,
            child: Text(
              '赞 ${deck.likeCount + (liked ? 1 : 0)}',
              style: DeckCenterTheme.textStyle(
                8,
                color: DeckCenterTheme.danger,
              ),
            ),
          ),
        if (onLike != null && deck.rank > 0)
          Positioned(
            left: 312,
            top: 18,
            child: Text(
              '天梯 #${deck.rank}',
              style: DeckCenterTheme.textStyle(8, color: DeckCenterTheme.gold),
            ),
          ),
        if (onLike != null)
          Positioned(
            left: 544,
            top: 10,
            child: _HeaderButton(
              key: const Key('deck-detail-like'),
              width: 74,
              label: liked ? '已点赞' : '点赞',
              color: DeckCenterTheme.danger,
              onPressed: liked ? null : onLike,
            ),
          ),
        Positioned(
          left: 626,
          top: 10,
          child: _HeaderButton(
            key: const Key('deck-detail-copy-ydk'),
            width: 88,
            label: '复制 YDK',
            color: DeckCenterTheme.muted,
            onPressed: onExport,
          ),
        ),
        Positioned(
          left: 722,
          top: 10,
          child: _HeaderButton(
            key: const Key('deck-detail-save-local'),
            width: 104,
            label: copying ? '保存中…' : '保存到本地',
            color: DeckCenterTheme.background,
            background: DeckCenterTheme.cyan,
            onPressed: onSave,
          ),
        ),
      ],
    ),
  );
}

class _HeaderButton extends StatelessWidget {
  const _HeaderButton({
    super.key,
    required this.width,
    required this.label,
    required this.color,
    required this.onPressed,
    this.background,
  });

  final double width;
  final String label;
  final Color color;
  final Color? background;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: 28,
    child: TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        padding: EdgeInsets.zero,
        backgroundColor: background,
        foregroundColor: color,
        disabledForegroundColor: color.withValues(alpha: .55),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(2),
          side: BorderSide(color: background ?? DeckCenterTheme.border),
        ),
        textStyle: DeckCenterTheme.textStyle(8, color: color),
      ),
      child: Text(label),
    ),
  );
}

class _ZoneTitle extends StatelessWidget {
  const _ZoneTitle({
    required this.label,
    required this.color,
    required this.size,
  });
  final String label;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Text(
    label,
    style: DeckCenterTheme.textStyle(
      size,
      color: color,
      weight: FontWeight.w600,
    ),
  );
}

class _DeckGrid extends StatelessWidget {
  const _DeckGrid({
    super.key,
    required this.cards,
    required this.rows,
    required this.onCardTap,
  });
  final List<DeckCard> cards;
  final int rows;
  final void Function(int code) onCardTap;

  @override
  Widget build(BuildContext context) {
    if (cards.isEmpty) {
      return Align(
        alignment: Alignment.topLeft,
        child: Text(
          '（空）',
          style: DeckCenterTheme.textStyle(8, color: DeckCenterTheme.faint),
        ),
      );
    }
    return GridView.builder(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      padding: EdgeInsets.zero,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: rows,
        mainAxisExtent: 44,
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
      ),
      itemCount: cards.length,
      itemBuilder: (context, index) =>
          _DetailCard(card: cards[index], onTap: onCardTap),
    );
  }
}

class _DetailCard extends StatelessWidget {
  const _DetailCard({required this.card, required this.onTap});
  final DeckCard card;
  final void Function(int code) onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    key: Key('deck-detail-card-${card.code}'),
    onTap: () => onTap(card.code),
    child: Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(1),
          child: CardImage(code: card.code, width: 44, height: 64),
        ),
        if (card.count > 1)
          Positioned(
            right: 2,
            bottom: 2,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
              color: DeckCenterTheme.background.withValues(alpha: .86),
              child: Text(
                '×${card.count}',
                style: DeckCenterTheme.textStyle(
                  7,
                  color: DeckCenterTheme.cyan,
                  weight: FontWeight.w700,
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          message,
          style: DeckCenterTheme.textStyle(10, color: DeckCenterTheme.body),
        ),
        const SizedBox(height: 8),
        TextButton(onPressed: onRetry, child: const Text('重试')),
      ],
    ),
  );
}
