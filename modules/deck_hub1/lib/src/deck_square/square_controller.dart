import 'dart:async';
import 'dart:collection';
import 'dart:developer' as console;
import 'package:flutter/foundation.dart';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:resource_data/deck_info.dart' show DeckSummary;
import 'package:resource_deck_mdpro3/services/deck_api_client.dart';
import 'square_error_message.dart';

part 'square_controller.g.dart';

/// 卡组市场排序方式。
enum SquareSort { latest, like, rank }

/// 卡组市场列表状态。
class SquareState {
  const SquareState({
    this.decks = const [],
    this.page = 0,
    this.total = 0,
    this.keyword = '',
    this.sort = SquareSort.latest,
    this.loading = false,
    this.error,
    this.coverFallbacks = const {},
    this.enableCoverFallback = false,
  });

  final List<DeckSummary> decks;
  final int page;
  final int total;
  final String keyword;
  final SquareSort sort;
  final bool loading;
  final String? error;

  /// 无封面卡组经详情接口兜底解析出的封面卡密（deckId → code）。
  final Map<String, int> coverFallbacks;

  /// 是否允许对可见的无封面卡组拉详情兜底；仅真实加载的列表开启。
  final bool enableCoverFallback;

  static const pageSize = 150;

  bool get hasMore => page * pageSize < total;

  SquareState copyWith({
    List<DeckSummary>? decks,
    int? page,
    int? total,
    String? keyword,
    SquareSort? sort,
    bool? loading,
    String? error,
    Map<String, int>? coverFallbacks,
    bool? enableCoverFallback,
  }) {
    return SquareState(
      decks: decks ?? this.decks,
      page: page ?? this.page,
      total: total ?? this.total,
      keyword: keyword ?? this.keyword,
      sort: sort ?? this.sort,
      loading: loading ?? this.loading,
      error: error,
      coverFallbacks: coverFallbacks ?? this.coverFallbacks,
      enableCoverFallback: enableCoverFallback ?? this.enableCoverFallback,
    );
  }
}

/// 卡组市场控制器：MDPro3 卡组广场（分页/搜索/排序）。
@Riverpod(keepAlive: true)
class SquareController extends _$SquareController {
  final DeckApiClient _api = DeckApiClient();

  final Map<String, int> _coverFallbacks = {};
  final Set<String> _coverFallbackTried = {};
  final Queue<String> _coverFallbackQueue = Queue();
  int _coverFallbackActive = 0;
  bool _disposed = false;
  static const int _coverFallbackConcurrency = 3;

  @override
  SquareState build() {
    ref.onDispose(() => _disposed = true);
    Future.microtask(refresh);
    return const SquareState();
  }

  /// 无封面卡组兜底：最多同时拉 3 个详情（只对可见 Tile 触发），
  /// 成功后把主卡组首卡作为封面写回 [SquareState.coverFallbacks]。
  void ensureCoverFallback(String deckId) {
    if (_disposed || deckId.isEmpty) return;
    if (_coverFallbacks.containsKey(deckId) ||
        _coverFallbackTried.contains(deckId)) {
      return;
    }
    _coverFallbackTried.add(deckId);
    _coverFallbackQueue.add(deckId);
    _pumpCoverFallback();
  }

  void _pumpCoverFallback() {
    while (!_disposed &&
        _coverFallbackActive < _coverFallbackConcurrency &&
        _coverFallbackQueue.isNotEmpty) {
      final deckId = _coverFallbackQueue.removeFirst();
      _coverFallbackActive++;
      unawaited(_resolveCoverFallback(deckId));
    }
  }

  Future<void> _resolveCoverFallback(String deckId) async {
    try {
      final code = await fetchFallbackCoverCode(deckId);
      if (_disposed || code == null || code <= 0) return;
      _coverFallbacks[deckId] = code;
      state = state.copyWith(coverFallbacks: Map.unmodifiable(_coverFallbacks));
    } catch (_) {
      // 详情失败保留卡背占位，不反复请求。
    } finally {
      _coverFallbackActive--;
      _pumpCoverFallback();
    }
  }

  /// 拉取卡组详情并取主卡组（其次额外卡组）首卡作为兜底封面。
  @protected
  Future<int?> fetchFallbackCoverCode(String deckId) async {
    final detail = await _api.fetchDeckDetail(deckId);
    if (detail.mainDeck.isNotEmpty) return detail.mainDeck.first.code;
    if (detail.extraDeck.isNotEmpty) return detail.extraDeck.first.code;
    return null;
  }

  /// 重新加载第一页（换关键词/排序时调用）。
  Future<void> refresh({String? keyword, SquareSort? sort}) async {
    state = SquareState(
      keyword: keyword ?? state.keyword,
      sort: sort ?? state.sort,
      loading: true,
      coverFallbacks: Map.unmodifiable(_coverFallbacks),
      enableCoverFallback: state.enableCoverFallback,
    );
    await _loadPage(1, append: false);
  }

  /// 加载下一页。
  Future<void> loadMore() async {
    if (state.loading || !state.hasMore) return;
    state = state.copyWith(loading: true);
    await _loadPage(state.page + 1, append: true);
  }

  Future<void> _loadPage(int page, {required bool append}) async {
    try {
      final result = await _api.fetchDeckList(
        page: page,
        size: SquareState.pageSize,
        keyword: state.keyword.isEmpty ? null : state.keyword,
        sortLike: state.sort == SquareSort.like,
        sortRank: state.sort == SquareSort.rank,
      );
      state = state.copyWith(
        decks: append ? [...state.decks, ...result.decks] : result.decks,
        page: result.page,
        total: result.total,
        loading: false,
        coverFallbacks: Map.unmodifiable(_coverFallbacks),
        enableCoverFallback: true,
      );
    } catch (e, stack) {
      console.log('卡组市场请求失败', error: e, stackTrace: stack);
      if (kDebugMode) debugPrint('[DeckSquare] 请求失败: $e\n$stack');
      state = state.copyWith(loading: false, error: squareErrorMessage(e));
    }
  }
}
