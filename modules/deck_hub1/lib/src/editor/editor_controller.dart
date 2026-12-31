import 'package:biz/service_singleton.dart';
import 'package:flutter/foundation.dart' show debugPrint, protected;
import 'package:biz/ygo_data_service.dart';
import '../card_pool/card_pool_env.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:resource_data/card_info.dart';
import 'package:resource_data/deck_info.dart';
import 'package:resource_data/lf_table.dart';

import '../widgets/card_search_filter.dart';
import 'editor_rules.dart';

part 'editor_controller.g.dart';

/// copyWith 中可空字段（selectedBanlistHash）的「未传」哨兵。
const Object _unset = Object();

/// 编辑器状态：卡组内容 + 校验信息 + 卡池搜索结果。
class EditorState {
  const EditorState({
    required this.deck,
    this.validationErrors = const [],
    this.searchResults = const [],
    this.searching = false,
    this.searchFailed = false,
    this.lastAddResult,
    this.dirty = false,
    this.environment = CardPoolEnv.ocg,
    this.availableBanlists = const [],
    this.selectedBanlistHash,
    this.loadingBanlists = false,
    this.query = '',
    this.filter = CardSearchFilter.defaults,
  });

  final DeckEditState deck;
  final List<String> validationErrors;
  final List<CardInfo> searchResults;
  final bool searching;
  final bool searchFailed;
  final AddCardResult? lastAddResult;
  final bool dirty;

  final CardPoolEnv environment;

  /// 当前环境已加载的禁限卡表（按日期倒序）。
  final List<LfTable> availableBanlists;

  /// 当前选中的禁限卡表 hash。
  final int? selectedBanlistHash;

  /// 是否正在加载禁限卡表。
  final bool loadingBanlists;

  /// 当前搜索关键字（卡池左栏）。
  final String query;

  /// 卡池搜索的类别/子类筛选。
  final CardSearchFilter filter;

  bool get hasErrors => validationErrors.isNotEmpty;

  EditorState copyWith({
    DeckEditState? deck,
    List<String>? validationErrors,
    List<CardInfo>? searchResults,
    bool? searching,
    bool? searchFailed,
    AddCardResult? lastAddResult,
    bool? dirty,
    CardPoolEnv? environment,
    List<LfTable>? availableBanlists,
    Object? selectedBanlistHash = _unset,
    bool? loadingBanlists,
    String? query,
    CardSearchFilter? filter,
  }) {
    return EditorState(
      deck: deck ?? this.deck,
      validationErrors: validationErrors ?? this.validationErrors,
      searchResults: searchResults ?? this.searchResults,
      searching: searching ?? this.searching,
      searchFailed: searchFailed ?? this.searchFailed,
      lastAddResult: lastAddResult,
      dirty: dirty ?? this.dirty,
      environment: environment ?? this.environment,
      availableBanlists: availableBanlists ?? this.availableBanlists,
      selectedBanlistHash: identical(selectedBanlistHash, _unset)
          ? this.selectedBanlistHash
          : selectedBanlistHash as int?,
      loadingBanlists: loadingBanlists ?? this.loadingBanlists,
      query: query ?? this.query,
      filter: filter ?? this.filter,
    );
  }
}

/// 组卡编辑器控制器。
@Riverpod(keepAlive: true)
class EditorController extends _$EditorController {
  @override
  EditorState build() => EditorState(deck: DeckEditState());

  YgoDataService get _data => ServiceSingleton.instance.dataService;

  // 仅记录卡片增减，回退操作不影响名称、查询和禁限环境。
  final _past = <(DeckZone, DeckEditState)>[];
  final _future = <(DeckZone, DeckEditState)>[];
  bool hasHistory({required bool redo}) => (redo ? _future : _past).isNotEmpty;

  void _resetHistory() {
    _past.clear();
    _future.clear();
  }

  void _record(DeckZone zone, DeckEditState before) {
    _future.clear();
    if (_past.length >= 100) _past.removeAt(0);
    _past.add((zone, before));
  }

  DeckZone? undo() => _restore(_past, _future);
  DeckZone? redo() => _restore(_future, _past);

  DeckZone? _restore(
    List<(DeckZone, DeckEditState)> from,
    List<(DeckZone, DeckEditState)> to,
  ) {
    if (from.isEmpty) return null;
    final (zone, deck) = from.removeLast();
    to.add((zone, state.deck.copy()));
    deck.name = state.deck.name;
    state = state.copyWith(deck: deck, dirty: true);
    _revalidate();
    return zone;
  }

  /// 新建空白卡组。
  void newDeck() {
    _resetHistory();
    state = EditorState(deck: DeckEditState());
  }

  /// 载入既有卡组。
  void loadDeck(DeckInfo deck) {
    _resetHistory();
    state = EditorState(deck: DeckEditState.fromDeckInfo(deck));
    _revalidate();
    // 预热卡信息缓存（异步），完成后再次 _revalidate 刷新禁限校验与角标。
    // ignore: unawaited_futures
    warmCardCache();
  }

  void rename(String name) {
    state.deck.name = name;
    state = state.copyWith(deck: state.deck, dirty: true);
  }

  /// 加卡（自动路由到合法分区：额外怪 → extra，其余 → main）。
  AddCardResult addCard(CardInfo info) {
    final zone = allowedZones(info).contains(DeckZone.main)
        ? DeckZone.main
        : DeckZone.extra;
    return addCardTo(info, zone);
  }

  AddCardResult addCardTo(CardInfo info, DeckZone zone) {
    final before = state.deck.copy();
    final result = tryAddCard(state.deck, info, zone);
    if (result == AddCardResult.ok) _record(zone, before);
    state = state.copyWith(
      lastAddResult: result,
      dirty: state.dirty || result == AddCardResult.ok,
    );
    if (result == AddCardResult.ok) _revalidate();
    return result;
  }

  bool removeCard(int code, DeckZone zone) {
    final before = state.deck.copy();
    final removed = tryRemoveCard(state.deck, code, zone);
    if (removed) {
      _record(zone, before);
      state = state.copyWith(dirty: true);
      _revalidate();
    }
    return removed;
  }

  /// 搜索卡池（关键字 + 类别/子类筛选，searchCombined 粗筛 + 本地精筛）。
  Future<void> search(String keyword) async {
    state = state.copyWith(query: keyword.trim());
    await _runSearch();
  }

  Future<void> toggleCategory(CardCategory category) =>
      applyFilter(state.filter.toggleCategory(category));

  /// 一次提交整个筛选草稿，保留现有搜索词、环境与禁限表。
  Future<void> applyFilter(CardSearchFilter filter) async {
    state = state.copyWith(filter: filter);
    await _runSearch();
  }

  int _searchSequence = 0;

  Future<void> _runSearch() async {
    final request = ++_searchSequence;
    final q = state.query;
    final filter = state.filter;
    if (q.isEmpty && filter.isEmpty) {
      state = state.copyWith(
        searchResults: const [],
        searching: false,
        searchFailed: false,
      );
      return;
    }
    state = state.copyWith(searching: true, searchFailed: false);
    try {
      final broadMask = filter.broadTypeMask;
      final results = await _data.searchCombined(
        query: q.isEmpty ? null : q,
        cardType: broadMask == 0 ? null : broadMask,
        maxResults: 100000,
      );
      if (!ref.mounted || request != _searchSequence) return;
      final filtered = filter.isEmpty
          ? results
          : results.where(filter.matches).toList();
      state = state.copyWith(searchResults: filtered, searching: false);
    } catch (error) {
      if (!ref.mounted || request != _searchSequence) return;
      debugPrint('[DeckEditor] 卡池查询失败：$error');
      state = state.copyWith(
        searchResults: const [],
        searching: false,
        searchFailed: true,
      );
    }
  }

  /// 保存到本地（ygo_deck_mycard）。
  Future<bool> save() async {
    final ok = await _data.saveDeck(state.deck.toDeckInfo());
    if (ok) state = state.copyWith(dirty: false);
    return ok;
  }

  /// 云端保存成功后清除脏标记（内容已与云端一致，不落本地）。
  void markSaved() {
    state = state.copyWith(dirty: false);
  }

  /// 当前选中的禁限卡表（未选中或未加载时返回 null）。
  LfTable? resolveBanlist() {
    final hash = state.selectedBanlistHash;
    if (hash == null) return null;
    for (final t in state.availableBanlists) {
      if (t.hash == hash) return t;
    }
    // 等待室会话传入的 lfTableHash 可能不在当前环境默认列表里，回退数据服务。
    try {
      return _data.getLfTable(hash);
    } catch (_) {
      return null;
    }
  }

  /// 查询某卡的禁限状态文本（禁止/限制/准限制）；无限制返回 null。
  String? banlistStatusOf(int code) {
    final table = resolveBanlist();
    if (table == null) return null;
    final status = table.getLimitText(code);
    return status == '无限制' ? null : status;
  }

  @protected
  Map<int, LfTable> cachedBanlists(CardPoolEnv env) =>
      _data.getAllLfTable(type: env.config.type);

  /// 等待室指定的表优先于默认环境，保留房间使用的历史版本。
  Future<void> loadRoomBanlist(int hash) async {
    if (hash != 0) {
      for (final env in const [
        CardPoolEnv.env1103,
        CardPoolEnv.env1209,
        CardPoolEnv.ocg,
        CardPoolEnv.tcg,
        CardPoolEnv.env408,
      ]) {
        if (_tablesFor(env).any((table) => table.hash == hash)) {
          await loadBanlists(env);
          break;
        }
      }
    }
    selectBanlist(hash);
  }

  List<LfTable> _tablesFor(CardPoolEnv env) {
    return env.tablesFor(cachedBanlists(env).values);
  }

  /// 启动时已预加载卡表，切换环境时直接读取缓存。
  Future<void> loadBanlists([CardPoolEnv? environment]) async {
    final env = environment ?? state.environment;
    // 1209 也可能在正式表里，切回 OCG 时应重新选择最新表。
    final current = env == state.environment ? state.selectedBanlistHash : null;
    state = state.copyWith(environment: env, loadingBanlists: true);
    try {
      final list = _tablesFor(env);
      final selected = (current != null && list.any((t) => t.hash == current))
          ? current
          : (list.isEmpty ? null : list.first.hash);
      state = state.copyWith(
        environment: env,
        availableBanlists: list,
        selectedBanlistHash: selected,
        loadingBanlists: false,
      );
    } catch (_) {
      state = state.copyWith(
        environment: env,
        availableBanlists: const [],
        selectedBanlistHash: null,
        loadingBanlists: false,
      );
    }
    _revalidate();
  }

  /// 切换禁限卡表（hash 为空表示不校验禁限）。
  void selectBanlist(int? hash) {
    state = state.copyWith(selectedBanlistHash: hash);
    _revalidate();
  }

  void setEnvironment(CardPoolEnv env) {
    if (env == state.environment) return;
    loadBanlists(env);
  }

  /// 预热卡组内所有卡的 CardInfo 缓存（供禁限角标与校验使用）。
  Future<void> warmCardCache() async {
    final codes = <int>{};
    for (final c in [
      ...state.deck.main,
      ...state.deck.extra,
      ...state.deck.side,
    ]) {
      codes.add(c.code);
    }
    await Future.wait(codes.map((c) => _data.getCard(c)));
    _revalidate();
  }

  /// 计算卡组合规错误：统一委托数据服务的 `validateDeck`。
  /// 离线组件测试可覆盖此方法，避免依赖全局服务注册。
  @protected
  List<String> validationErrorsFor(DeckEditState deck) {
    // 卡牌资料未加载完时不套用禁限表，只做结构/同名卡校验。
    final hash = _allCardsLoaded ? (state.selectedBanlistHash ?? 0) : 0;
    final result = _data.validateDeck(
      _expandCards(deck.main),
      _expandCards(deck.extra),
      _expandCards(deck.side),
      hash,
    );
    return result?.errors ?? const [];
  }

  void _revalidate() {
    state = state.copyWith(validationErrors: validationErrorsFor(state.deck));
  }

  List<CardInfo> _expandCards(List<DeckCard> cards) {
    final result = <CardInfo>[];
    for (final c in cards) {
      final info =
          _data.getCardCached(c.code) ??
          CardInfo(code: c.code, type: 1, name: '${c.code}');
      for (var i = 0; i < c.count; i++) {
        result.add(info);
      }
    }
    return result;
  }

  bool get _allCardsLoaded {
    for (final c in [
      ...state.deck.main,
      ...state.deck.extra,
      ...state.deck.side,
    ]) {
      if (_data.getCardCached(c.code) == null) return false;
    }
    return true;
  }
}
