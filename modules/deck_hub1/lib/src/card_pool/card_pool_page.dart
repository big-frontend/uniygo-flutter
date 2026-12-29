import 'dart:async';

import 'package:biz/service_singleton.dart';
import 'package:biz/theme/duel_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:resource_data/card_info.dart';
import 'package:resource_data/env_config.dart';
import 'package:resource_data/lf_table.dart';

import '../deck_theme.dart';
import '../editor/card_filter_dialog.dart';
import '../editor/card_search_filter.dart';
import '../widgets/deck_toolbar.dart';
import 'card_wall.dart';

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

/// 卡池环境：决定禁限卡表来源与卡池范围。
///
/// - [ocg] / [tcg]：共用正式环境的 lflist（同一文件内含 OCG 与 TCG 两套卡表）。
/// - [env408]：408 环境的 lflist，其「禁止」项同时承担「408 卡池外」的职责，
///   因此 408 下按禁止项过滤卡池，只列 408 可用卡。
enum CardPoolEnv {
  ocg('OCG'),
  tcg('TCG'),
  env408('408');

  const CardPoolEnv(this.label);

  final String label;

  EnvConfig get config =>
      this == CardPoolEnv.env408 ? EnvConfig.env408 : EnvConfig.production;
}

/// 卡池页：全屏无边框的 3D 卡墙（无页头/面板/标题），控件以悬浮玻璃条压在卡墙上。
///
/// 卡片按弧形墙面做透视旋转（离屏心越远转向越大），悬停时跟随指针倾斜放大；
/// 检索与筛选复用组卡编辑器同一套 [CardSearchFilter] / [CardFilterDialog]；
/// 环境（OCG / TCG / 408）决定禁限卡表，408 还会按禁限表的禁止项收窄卡池。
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

  /// 切换卡池环境：重载该环境禁限卡表（408 会据此收窄卡池）。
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
      final picked = _pickTable(tables.values, env);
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

  /// 表名里的日期（如 `2026.10`、`2026.10 TCG`、`2006.3.1`）转成可比较的整数。
  static final _tableDatePattern = RegExp(
    r'^(\d{4})\.(\d{1,2})(?:\.(\d{1,2}))?',
  );

  static int? _dateKey(String name) {
    final match = _tableDatePattern.firstMatch(name.trim());
    if (match == null) return null;
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = match.group(3) == null ? 0 : int.parse(match.group(3)!);
    return year * 10000 + month * 100 + day;
  }

  /// 从同一份 lflist 解析出的多套卡表里，挑出该环境最新的那一套。
  /// TCG 表名以 ` TCG` 结尾；OCG 与 408 取不带 TCG 的表。
  static LfTable? _pickTable(Iterable<LfTable> tables, CardPoolEnv env) {
    final wantTcg = env == CardPoolEnv.tcg;
    LfTable? best;
    var bestKey = -1;
    for (final table in tables) {
      if (table.name.toUpperCase().contains('TCG') != wantTcg) continue;
      final key = _dateKey(table.name);
      if (key == null || key <= bestKey) continue;
      bestKey = key;
      best = table;
    }
    return best;
  }

  /// 当前环境下实际展示的卡片。
  ///
  /// 408 的禁限表把「408 卡池外」的卡也列进禁止项，因此 408 直接按禁止项
  /// 过滤，只留 408 可用卡；OCG / TCG 保留全卡，只用角标标注禁限。
  List<CardInfo> get _visible {
    final table = _table;
    if (_env != CardPoolEnv.env408 || table == null) return _results;
    final infos = table.lfInfos;
    return [
      for (final card in _results)
        if (infos[card.code]?.limit != LfType.forbidden) card,
    ];
  }

  /// 卡片在当前环境禁限表里的状态文案；无限制/表未加载返回 null。
  String? _statusOf(int code) {
    final limit = _table?.lfInfos[code]?.limit;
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
        Positioned(
          right: 16,
          bottom: 12,
          child: SafeArea(top: false, child: _footer()),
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
              status: _statusOf(info.code),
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
      final search = SizedBox(width: 248, child: _glass(child: _searchField()));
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
            search,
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
              const Spacer(),
              search,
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

  Widget _banlistChip() => _glass(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Text(
        _banlistLabel,
        key: const ValueKey('card-pool-banlist-name'),
        style: DeckCenterTheme.textStyle(
          12,
          color: _banlistFailed ? DeckCenterTheme.gold : DeckCenterTheme.muted,
        ),
      ),
    ),
  );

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

  Widget _footer() => Text(
    _searching ? '检索中…' : '共 ${_visible.length} 张',
    key: const ValueKey('card-pool-count'),
    style: DeckCenterTheme.textStyle(12, color: DeckCenterTheme.muted),
  );
}
