import 'dart:async';

import 'package:biz/service_singleton.dart';
import 'package:biz/widgets/banlist_detail_dialog.dart';
import 'package:biz/theme/duel_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:resource_data/card_info.dart';
import 'package:resource_data/env_config.dart';
import 'package:resource_data/lf_table.dart';

import '../deck_theme.dart';
import '../widgets/card_filter_dialog.dart';
import '../widgets/card_search_filter.dart';
import '../widgets/deck_toolbar.dart';
import 'card_wall.dart';
import 'card_pool_env.dart';

export 'card_pool_env.dart';

/// 卡池检索委托：默认走全局数据服务，测试可注入假实现。
typedef CardPoolSearch =
    Future<List<CardInfo>> Function({
      String? query,
      int? cardType,
      int maxResults,
    });

/// 禁限卡表加载委托：默认走全局数据服务，测试可注入假实现。
typedef CardPoolBanlistLoader =
    Future<Map<int, LfTable>> Function(EnvConfig config);

Future<List<CardInfo>> _defaultSearch({
  String? query,
  int? cardType,
  int maxResults = 100000,
}) => ServiceSingleton.instance.dataService.searchCombined(
  query: query,
  cardType: cardType,
  maxResults: maxResults,
);

Future<Map<int, LfTable>> _defaultBanlistLoader(EnvConfig config) =>
    Future.value(
      ServiceSingleton.instance.dataService.getAllLfTable(type: config.type),
    );

/// 卡池页：全屏无边框的 3D 卡墙（无页头/面板/标题），控件以悬浮玻璃条压在卡墙上。
///
/// 卡片按弧形墙面做透视旋转（离屏心越远转向越大），悬停时跟随指针倾斜放大；
/// 检索与筛选复用组卡编辑器同一套 [CardSearchFilter] / [CardFilterDialog]；
/// 环境（OCG / TCG / 408 / 1103 / 1209）决定禁限卡表，怀旧环境隐藏禁止卡。
class CardPoolPage extends StatefulWidget {
  const CardPoolPage({super.key, this.search, this.banlistLoader});

  /// 检索委托；为空时使用数据服务的全卡检索。
  final CardPoolSearch? search;

  /// 禁限卡表加载委托；为空时使用数据服务。
  final CardPoolBanlistLoader? banlistLoader;

  @override
  State<CardPoolPage> createState() => _CardPoolPageState();
}

class _CardPoolPageState extends State<CardPoolPage> {
  /// 头部单行排布的最小宽度：环境/大类、禁限表与搜索/筛选并成一行。
  static const _singleHeaderBreakpoint = 900.0;

  /// 单行头部控件的顶部占位（顶部留白 10 + 控件高约 42 + 余量）。
  static const _singleHeaderReserve = 68.0;

  static bool _usesSingleHeader(double width) =>
      width >= _singleHeaderBreakpoint;

  final _search = TextEditingController();
  final _poolScroll = ScrollController();

  CardSearchFilter _filter = CardSearchFilter.defaults;
  List<CardInfo> _results = const [];
  bool _searching = true;
  bool _failed = false;

  CardPoolEnv _env = CardPoolEnv.ocg;
  LfTable? _table;
  bool _loadingBanlist = true;
  bool _banlistFailed = false;

  /// 检索序号：丢弃过期响应，避免连续输入时旧结果覆盖新结果。
  int _sequence = 0;

  /// 禁限卡表序号：切环境时丢弃上一次环境的迟到响应。
  int _banlistSequence = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_run());
    unawaited(_loadBanlist());
  }

  @override
  void dispose() {
    _search.dispose();
    _poolScroll.dispose();
    super.dispose();
  }

  bool _searchQueued = false;

  /// 搜索框输入回调：文本输入可能在 drawFrame 的语义刷新中送达（macOS 可复现），
  /// 帧内直接 setState 会触发「Build scheduled during frame」，此时推迟到帧后执行。
  void _onSearchChanged() {
    final binding = WidgetsBinding.instance;
    final phase = binding.schedulerPhase;
    if (phase == SchedulerPhase.persistentCallbacks ||
        phase == SchedulerPhase.midFrameMicrotasks) {
      if (_searchQueued) return;
      _searchQueued = true;
      binding.addPostFrameCallback((_) {
        _searchQueued = false;
        if (mounted) unawaited(_run());
      });
      return;
    }
    unawaited(_run());
  }

  Future<void> _run() async {
    final request = ++_sequence;
    final query = _search.text.trim();
    final filter = _filter;
    if (query.isEmpty && filter.isEmpty) {
      setState(() {
        _results = const [];
        _searching = false;
        _failed = false;
      });
      return;
    }
    setState(() {
      _searching = true;
      _failed = false;
    });
    try {
      final mask = filter.broadTypeMask;
      final search = widget.search ?? _defaultSearch;
      final raw = await search(
        query: query.isEmpty ? null : query,
        cardType: mask == 0 ? null : mask,
        maxResults: 100000,
      );
      if (!mounted || request != _sequence) return;
      setState(() {
        _results = filter.isEmpty ? raw : raw.where(filter.matches).toList();
        _searching = false;
      });
    } catch (_) {
      if (!mounted || request != _sequence) return;
      setState(() {
        _results = const [];
        _searching = false;
        _failed = true;
      });
    }
  }

  /// 切换卡池环境：重载该环境禁限卡表。
  void _switchEnv(CardPoolEnv env) {
    if (_env == env) return;
    setState(() {
      _env = env;
      _table = null;
    });
    unawaited(_loadBanlist());
  }

  Future<void> _loadBanlist() async {
    final request = ++_banlistSequence;
    final env = _env;
    setState(() {
      _loadingBanlist = true;
      _banlistFailed = false;
    });
    try {
      final loader = widget.banlistLoader ?? _defaultBanlistLoader;
      final tables = await loader(env.config);
      if (!mounted || request != _banlistSequence) return;
      final picked = env.tablesFor(tables.values).firstOrNull;
      setState(() {
        _table = picked;
        _loadingBanlist = false;
        _banlistFailed = picked == null;
      });
    } catch (_) {
      if (!mounted || request != _banlistSequence) return;
      setState(() {
        _table = null;
        _loadingBanlist = false;
        _banlistFailed = true;
      });
    }
  }

  LfType? _limitOf(CardInfo card) {
    final infos = _table?.lfInfos;
    return infos?[card.alias != 0 ? card.alias : card.code]?.limit ??
        infos?[card.code]?.limit;
  }

  List<CardInfo> get _visible {
    if (!_env.hideForbidden || _table == null) return _results;
    return [
      for (final card in _results)
        if (_limitOf(card) != LfType.forbidden) card,
    ];
  }

  String? _statusOf(CardInfo card) {
    final limit = _limitOf(card);
    return switch (limit) {
      LfType.forbidden => '禁止',
      LfType.limited => '限制',
      LfType.semiLimited => '准限制',
      _ => null,
    };
  }

  void _toggleCategory(CardCategory category) {
    _filter = _filter.toggleCategory(category);
    unawaited(_run());
  }

  Future<void> _openFilterDialog() async {
    FocusScope.of(context).unfocus();
    final next = await showDialog<CardSearchFilter>(
      useSafeArea: false,
      context: context,
      barrierColor: const Color(0xB8040810),
      builder: (_) => CardFilterDialog(initial: _filter),
    );
    if (next == null || !mounted || next == _filter) return;
    _filter = next;
    await _run();
  }

  /// 点卡片：全屏浮层展示放大的 3D 卡图与详情。
  void _inspect(CardInfo info) => showCardInspectDialog(context, info);

  @override
  Widget build(BuildContext context) => Scaffold(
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
        Positioned.fill(child: _wall()),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              child: _controls(),
            ),
          ),
        ),
      ],
    ),
  );

  // ── 卡墙 ──────────────────────────────────────────────────────

  Widget _wall() {
    if (_searching) {
      return const Center(
        child: CircularProgressIndicator(
          color: DeckCenterTheme.cyan,
          strokeWidth: 2,
        ),
      );
    }
    if (_failed) {
      return Center(
        child: TextButton.icon(
          key: const ValueKey('card-pool-retry'),
          onPressed: () => unawaited(_run()),
          icon: const Icon(Icons.refresh),
          label: const Text('卡池加载失败，点击重试'),
        ),
      );
    }
    final visible = _visible;
    if (visible.isEmpty) {
      return Center(
        child: Text(
          _filter.isEmpty && _search.text.trim().isEmpty
              ? '请选择卡片类型或输入卡名'
              : _results.isEmpty
              ? '暂无匹配卡片'
              : '${_env.label} 环境下无可用卡片',
          style: DeckCenterTheme.textStyle(13, color: DeckCenterTheme.muted),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, bounds) {
        final topReserve = _usesSingleHeader(bounds.maxWidth)
            ? _singleHeaderReserve
            : cardWallTopReserve;
        final metrics = cardWallMetrics(bounds, topReserve: topReserve);
        final gridWidth = bounds.maxWidth - cardWallSidePadding * 2;
        final halfWidth = gridWidth / 2;
        return GridView.builder(
          key: const PageStorageKey('card-pool-scroll'),
          controller: _poolScroll,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(
            cardWallSidePadding,
            topReserve,
            cardWallSidePadding,
            26,
          ),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: metrics.columns,
            childAspectRatio: cardWallAspect,
            mainAxisSpacing: metrics.gap,
            crossAxisSpacing: metrics.gap,
          ),
          itemCount: visible.length,
          itemBuilder: (context, index) {
            final info = visible[index];
            final column = index % metrics.columns;
            final centerX =
                column * (metrics.cellWidth + metrics.gap) +
                metrics.cellWidth / 2;
            final t = ((centerX - halfWidth) / halfWidth).clamp(-1.0, 1.0);
            return CardWallTile(
              key: ValueKey('card-pool-card-${info.code}'),
              info: info,
              status: _statusOf(info),
              yaw: -t * cardWallMaxYaw,
              onTap: () => _inspect(info),
            );
          },
        );
      },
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

  Widget _controls() => LayoutBuilder(
    builder: (context, bounds) {
      final back = Navigator.canPop(context) ? _backButton() : null;
      final search = _glass(child: _searchField());
      // 宽屏把环境/大类与禁限表并入同一行头部；窄屏保留第二行避免挤压。
      if (_usesSingleHeader(bounds.maxWidth)) {
        return Row(
          children: [
            if (back != null) ...[back, const SizedBox(width: 8)],
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _envCategoryBar(),
                    const SizedBox(width: 8),
                    _banlistChip(),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            _resultCount(),
            const SizedBox(width: 8),
            SizedBox(width: 248, child: search),
            const SizedBox(width: 8),
            _filterButton(),
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ?back,
              _resultCount(),
              const SizedBox(width: 8),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 248),
                    child: search,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _filterButton(),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: _envCategoryBar(),
                ),
              ),
              const SizedBox(width: 8),
              _banlistChip(),
            ],
          ),
        ],
      );
    },
  );

  Widget _backButton() => _glass(
    padding: EdgeInsets.zero,
    child: IconButton(
      key: const ValueKey('card-pool-back'),
      tooltip: '返回',
      onPressed: () => Navigator.maybePop(context),
      icon: const Icon(Icons.arrow_back_rounded, size: 20),
    ),
  );

  Widget _envCategoryBar() => _glass(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final env in CardPoolEnv.values)
          DeckFilter(
            key: Key('card-pool-env-${env.name}'),
            label: env.label,
            compact: true,
            selected: _env == env,
            onPressed: () => _switchEnv(env),
          ),
        Container(
          width: 1,
          height: 18,
          margin: const EdgeInsets.symmetric(horizontal: 6),
          color: Colors.white24,
        ),
        for (final category in CardCategory.values)
          DeckFilter(
            key: Key('card-pool-category-${category.name}'),
            label: category.label,
            compact: true,
            selected: _filter.includes(category),
            onPressed: () => _toggleCategory(category),
          ),
      ],
    ),
  );

  Widget _banlistChip() {
    final table = _table;
    return _glass(
      padding: EdgeInsets.zero,
      child: TextButton(
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          minimumSize: const Size(0, 36),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        onPressed: _loadingBanlist
            ? null
            : table == null
            ? _loadBanlist
            : () => BanlistDetailDialog.show(
                context,
                lfTable: table,
                cardLoader: (code) =>
                    ServiceSingleton.instance.dataService.getCard(code),
              ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _banlistLabel,
              key: const ValueKey('card-pool-banlist-name'),
              style: DeckCenterTheme.textStyle(
                12,
                color: _banlistFailed
                    ? DeckCenterTheme.gold
                    : DeckCenterTheme.cyan,
              ),
            ),
            if (!_loadingBanlist) ...[
              const SizedBox(width: 4),
              Icon(
                _banlistFailed ? Icons.refresh : Icons.list_alt_outlined,
                size: 16,
              ),
            ],
          ],
        ),
      ),
    );
  }

  String get _banlistLabel {
    if (_loadingBanlist) return '禁限表加载中…';
    if (_banlistFailed || _table == null) return '禁限表不可用';
    return '${_env.label} · ${_table!.name}';
  }

  Widget _searchField() => TextField(
    key: const Key('card-pool-search'),
    controller: _search,
    style: DeckCenterTheme.textStyle(14),
    textInputAction: TextInputAction.search,
    decoration: InputDecoration(
      hintText: '搜索卡名',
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
              key: const ValueKey('card-pool-search-clear'),
              tooltip: '清空搜索',
              padding: EdgeInsets.zero,
              icon: const Icon(Icons.close, size: 17),
              onPressed: () {
                _search.clear();
                unawaited(_run());
              },
            ),
    ),
    onChanged: (_) => _onSearchChanged(),
  );

  Widget _filterButton() {
    final count = _filter.conditionCount;
    return TextButton(
      key: const Key('card-pool-filter'),
      style: TextButton.styleFrom(
        backgroundColor: const Color(0xCC070C15),
        side: const BorderSide(color: Colors.white12),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        minimumSize: const Size(40, 38),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      onPressed: _openFilterDialog,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Badge.count(
            offset: const Offset(9, -7),
            count: count,
            isLabelVisible: count > 0,
            backgroundColor: DuelColors.accent,
            textColor: DuelColors.inkOnAccent,
            child: const Icon(
              Icons.tune_rounded,
              size: 20,
              semanticLabel: '卡池筛选',
            ),
          ),
          const SizedBox(width: 6),
          const Text('筛选'),
        ],
      ),
    );
  }

  Widget _resultCount() => _glass(
    child: Text(
      _searching ? '检索中…' : '共 ${_visible.length} 张',
      key: const ValueKey('card-pool-count'),
      style: DeckCenterTheme.textStyle(12, color: DeckCenterTheme.cyan),
    ),
  );
}
