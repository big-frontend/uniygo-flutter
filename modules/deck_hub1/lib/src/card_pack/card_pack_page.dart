import 'dart:async';

import 'package:biz/theme/duel_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:resource_data/card_info.dart';
import 'package:resource_pack_ygoprodeck/ygo_pack_ygoprodeck.dart';

import '../card_pool/card_wall.dart';
import '../deck_theme.dart';

/// 卡包列表加载委托；为空时走 YGOPRODeck `cardsets.php`。
typedef CardPackLoader = Future<List<YgoprodeckPack>> Function();

/// 卡包内卡片加载委托；为空时走 YGOPRODeck `cardinfo.php?cardset=`。
typedef CardPackCardsLoader = Future<List<CardInfo>> Function(String packName);

Future<List<YgoprodeckPack>> _defaultLoadPacks() async {
  final client = YgoprodeckPackApiClient();
  try {
    return await client.fetchPacks();
  } finally {
    client.dispose();
  }
}

Future<List<CardInfo>> _defaultLoadCards(String packName) async {
  final client = YgoprodeckPackApiClient();
  try {
    return await client.fetchPackCards(packName);
  } finally {
    client.dispose();
  }
}

/// 卡包页：浏览 YGOPRODeck 收录的卡包，点开卡包后复用卡池的 3D 卡墙展示该包卡片。
///
/// 视觉沿用卡池页：全屏深色背景、悬浮玻璃控件；卡包封面缺失时用编号生成封面。
class CardPackPage extends StatefulWidget {
  const CardPackPage({super.key, this.loadPacks, this.loadCards});

  /// 卡包列表加载委托；为空时请求 YGOPRODeck。
  final CardPackLoader? loadPacks;

  /// 卡包内卡片加载委托；为空时请求 YGOPRODeck。
  final CardPackCardsLoader? loadCards;

  @override
  State<CardPackPage> createState() => _CardPackPageState();
}

class _CardPackPageState extends State<CardPackPage> {
  /// 列表态控件只有一行，详情态控件同样一行，留足控件高度即可。
  static const _listTopReserve = 64.0;
  static const _detailTopReserve = 66.0;

  final _search = TextEditingController();

  List<YgoprodeckPack> _packs = const [];
  bool _loadingPacks = true;
  bool _packsFailed = false;
  int _packsSequence = 0;

  YgoprodeckPack? _selected;
  List<CardInfo> _cards = const [];
  bool _loadingCards = false;
  bool _cardsFailed = false;
  int _cardsSequence = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_loadPacks());
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _searchQueued = false;

  /// 搜索框输入回调：文本输入可能在 drawFrame 的语义刷新中送达（macOS 可复现），
  /// 帧内直接 setState 会触发「Build scheduled during frame」，此时推迟到帧后执行。
  void _onPackSearchChanged() {
    final binding = WidgetsBinding.instance;
    final phase = binding.schedulerPhase;
    if (phase == SchedulerPhase.persistentCallbacks ||
        phase == SchedulerPhase.midFrameMicrotasks) {
      if (_searchQueued) return;
      _searchQueued = true;
      binding.addPostFrameCallback((_) {
        _searchQueued = false;
        if (mounted) setState(() {});
      });
      return;
    }
    setState(() {});
  }

  Future<void> _loadPacks() async {
    final request = ++_packsSequence;
    setState(() {
      _loadingPacks = true;
      _packsFailed = false;
    });
    try {
      final loader = widget.loadPacks ?? _defaultLoadPacks;
      final packs = await loader();
      if (!mounted || request != _packsSequence) return;
      setState(() {
        _packs = packs;
        _loadingPacks = false;
      });
    } catch (_) {
      if (!mounted || request != _packsSequence) return;
      setState(() {
        _packs = const [];
        _loadingPacks = false;
        _packsFailed = true;
      });
    }
  }

  Future<void> _openPack(YgoprodeckPack pack) async {
    FocusScope.of(context).unfocus();
    final request = ++_cardsSequence;
    setState(() {
      _selected = pack;
      _cards = const [];
      _loadingCards = true;
      _cardsFailed = false;
    });
    try {
      final loader = widget.loadCards ?? _defaultLoadCards;
      final cards = await loader(pack.name);
      if (!mounted || request != _cardsSequence) return;
      setState(() {
        _cards = cards;
        _loadingCards = false;
      });
    } catch (_) {
      if (!mounted || request != _cardsSequence) return;
      setState(() {
        _cards = const [];
        _loadingCards = false;
        _cardsFailed = true;
      });
    }
  }

  void _closePack() {
    _cardsSequence++;
    setState(() {
      _selected = null;
      _cards = const [];
      _loadingCards = false;
      _cardsFailed = false;
    });
  }

  List<YgoprodeckPack> get _visiblePacks {
    final query = _search.text.trim().toLowerCase();
    if (query.isEmpty) return _packs;
    return [
      for (final pack in _packs)
        if (pack.name.toLowerCase().contains(query) ||
            pack.code.toLowerCase().contains(query))
          pack,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    return Scaffold(
      backgroundColor: const Color(0xFF05080F),
      body: Stack(
        children: [
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(0, -0.15),
                  radius: 1.15,
                  colors: [Color(0xFF152740), Color(0xFF05080F)],
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: selected == null ? _packList() : _packCardsWall(selected),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                child: selected == null
                    ? _listControls()
                    : _detailControls(selected),
              ),
            ),
          ),
          Positioned(
            right: 16,
            bottom: 12,
            child: SafeArea(top: false, child: _footer(selected)),
          ),
        ],
      ),
    );
  }

  // ── 悬浮控件 ──────────────────────────────────────────────────

  Widget _glass({required Widget child, EdgeInsets? padding}) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xCC070C15),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: Colors.white12),
    ),
    child: Padding(
      padding:
          padding ?? const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: child,
    ),
  );

  Widget _backButton({
    required String tooltip,
    required VoidCallback onPressed,
  }) => _glass(
    padding: EdgeInsets.zero,
    child: IconButton(
      key: const ValueKey('card-pack-back'),
      tooltip: tooltip,
      onPressed: onPressed,
      icon: const Icon(Icons.arrow_back_rounded, size: 20),
    ),
  );

  Widget _listControls() => Row(
    children: [
      if (Navigator.canPop(context))
        _backButton(
          tooltip: '返回',
          onPressed: () => Navigator.maybePop(context),
        ),
      const Spacer(),
      SizedBox(
        width: 248,
        child: _glass(
          child: TextField(
            key: const Key('card-pack-search'),
            controller: _search,
            style: DeckCenterTheme.textStyle(14),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: '搜索卡包名或编号',
              isDense: true,
              filled: false,
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
              prefixIcon: const Icon(
                Icons.search_rounded,
                size: 19,
                color: DuelColors.textMuted,
              ),
              prefixIconConstraints: const BoxConstraints(minWidth: 30),
              suffixIcon: _search.text.isEmpty
                  ? const SizedBox.shrink()
                  : IconButton(
                      key: const ValueKey('card-pack-search-clear'),
                      tooltip: '清空搜索',
                      padding: EdgeInsets.zero,
                      icon: const Icon(Icons.close, size: 17),
                      onPressed: () {
                        _search.clear();
                        setState(() {});
                      },
                    ),
            ),
            onChanged: (_) => _onPackSearchChanged(),
          ),
        ),
      ),
    ],
  );

  Widget _detailControls(YgoprodeckPack pack) => Row(
    children: [
      _backButton(tooltip: '返回卡包列表', onPressed: _closePack),
      const SizedBox(width: 8),
      Expanded(
        child: _glass(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    pack.name,
                    key: const ValueKey('card-pack-title'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DeckCenterTheme.textStyle(
                      14,
                      weight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '${pack.code} · ${pack.cardCount} 张',
                  key: const ValueKey('card-pack-meta'),
                  style: DeckCenterTheme.textStyle(
                    12,
                    color: DeckCenterTheme.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ],
  );

  Widget _footer(YgoprodeckPack? selected) {
    final String text;
    if (selected == null) {
      text = _loadingPacks ? '卡包加载中…' : '共 ${_visiblePacks.length} 个卡包';
    } else {
      text = _loadingCards ? '卡片加载中…' : '共 ${_cards.length} 张';
    }
    return Text(
      text,
      key: const ValueKey('card-pack-count'),
      style: DeckCenterTheme.textStyle(12, color: DeckCenterTheme.muted),
    );
  }

  // ── 卡包列表 ──────────────────────────────────────────────────

  Widget _packList() {
    if (_loadingPacks) {
      return const Center(
        child: CircularProgressIndicator(
          color: DeckCenterTheme.cyan,
          strokeWidth: 2,
        ),
      );
    }
    if (_packsFailed) {
      return Center(
        child: TextButton.icon(
          key: const ValueKey('card-pack-retry'),
          onPressed: () => unawaited(_loadPacks()),
          icon: const Icon(Icons.refresh),
          label: const Text('卡包加载失败，点击重试'),
        ),
      );
    }
    final visible = _visiblePacks;
    if (visible.isEmpty) {
      return Center(
        key: const ValueKey('empty-card-packs'),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.inventory_2_outlined,
              size: 42,
              color: DeckCenterTheme.faint,
            ),
            const SizedBox(height: 12),
            Text(
              _packs.isEmpty ? '暂无卡包' : '未找到匹配的卡包',
              style: DeckCenterTheme.textStyle(15, color: DeckCenterTheme.body),
            ),
            if (_packs.isNotEmpty)
              TextButton(
                onPressed: () {
                  _search.clear();
                  setState(() {});
                },
                child: const Text('查看全部'),
              ),
          ],
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, bounds) => GridView.builder(
        key: const PageStorageKey('card-pack-list-scroll'),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(14, _listTopReserve, 14, 26),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 190,
          childAspectRatio: 0.72,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
        ),
        itemCount: visible.length,
        itemBuilder: (context, index) {
          final pack = visible[index];
          return _CardPackTile(
            key: ValueKey('card-pack-card-${pack.name}'),
            pack: pack,
            onTap: () => unawaited(_openPack(pack)),
          );
        },
      ),
    );
  }

  // ── 卡包内卡片（复用卡池 3D 卡墙）──────────────────────────────

  Widget _packCardsWall(YgoprodeckPack pack) {
    if (_loadingCards) {
      return const Center(
        child: CircularProgressIndicator(
          color: DeckCenterTheme.cyan,
          strokeWidth: 2,
        ),
      );
    }
    if (_cardsFailed) {
      return Center(
        child: TextButton.icon(
          key: const ValueKey('card-pack-cards-retry'),
          onPressed: () => unawaited(_openPack(pack)),
          icon: const Icon(Icons.refresh),
          label: const Text('卡片加载失败，点击重试'),
        ),
      );
    }
    if (_cards.isEmpty) {
      return Center(
        child: Text(
          '该卡包暂无卡片',
          style: DeckCenterTheme.textStyle(13, color: DeckCenterTheme.muted),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, bounds) {
        final metrics = cardWallMetrics(bounds, topReserve: _detailTopReserve);
        final gridWidth = bounds.maxWidth - cardWallSidePadding * 2;
        final halfWidth = gridWidth / 2;
        return GridView.builder(
          key: PageStorageKey('card-pack-scroll-${pack.name}'),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(
            cardWallSidePadding,
            _detailTopReserve,
            cardWallSidePadding,
            26,
          ),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: metrics.columns,
            childAspectRatio: cardWallAspect,
            mainAxisSpacing: metrics.gap,
            crossAxisSpacing: metrics.gap,
          ),
          itemCount: _cards.length,
          itemBuilder: (context, index) {
            final info = _cards[index];
            final column = index % metrics.columns;
            final centerX =
                column * (metrics.cellWidth + metrics.gap) +
                metrics.cellWidth / 2;
            final t = ((centerX - halfWidth) / halfWidth).clamp(-1.0, 1.0);
            return CardWallTile(
              key: ValueKey('card-pack-card-${info.code}'),
              keyPrefix: 'card-pack',
              info: info,
              yaw: -t * cardWallMaxYaw,
              onTap: () => showCardInspectDialog(context, info),
            );
          },
        );
      },
    );
  }
}

/// 卡包封面卡片：优先展示来源封面图，缺失或加载失败时用编号生成封面。
class _CardPackTile extends StatefulWidget {
  const _CardPackTile({super.key, required this.pack, required this.onTap});

  final YgoprodeckPack pack;
  final VoidCallback onTap;

  @override
  State<_CardPackTile> createState() => _CardPackTileState();
}

class _CardPackTileState extends State<_CardPackTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final pack = widget.pack;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Transform.scale(
        scale: _hovered ? 1.03 : 1.0,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: ValueKey('card-pack-tap-${pack.name}'),
            onTap: widget.onTap,
            borderRadius: BorderRadius.circular(10),
            hoverColor: DuelColors.accent.withValues(alpha: .08),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(
                        color: _hovered
                            ? DuelColors.accent.withValues(alpha: .7)
                            : Colors.white12,
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: _cover(pack),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  pack.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: DeckCenterTheme.textStyle(12, weight: FontWeight.w500),
                ),
                const SizedBox(height: 2),
                Text(
                  pack.releaseDate == null
                      ? '${pack.code} · ${pack.cardCount} 张'
                      : '${pack.code} · ${pack.cardCount} 张 · ${pack.releaseDate}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: DeckCenterTheme.textStyle(
                    10,
                    color: DeckCenterTheme.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _cover(YgoprodeckPack pack) {
    final url = pack.imageUrl;
    if (url == null) return _fallbackCover(pack);
    return Image.network(
      url,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => _fallbackCover(pack),
      loadingBuilder: (context, child, progress) =>
          progress == null ? child : _fallbackCover(pack),
    );
  }

  Widget _fallbackCover(YgoprodeckPack pack) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF1B3A57), Color(0xFF0A1420)],
      ),
    ),
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.style_rounded,
            size: 26,
            color: DeckCenterTheme.cyan,
          ),
          const SizedBox(height: 8),
          Text(
            pack.code,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: DeckCenterTheme.textStyle(
              18,
              weight: FontWeight.w800,
              spacing: 1,
            ),
          ),
        ],
      ),
    ),
  );
}
