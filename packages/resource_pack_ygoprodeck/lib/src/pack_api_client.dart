import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:resource_card_ygoprodeck/ygo_card_ygoprodeck_api.dart'
    show YgoprodeckApiClient;
import 'package:resource_data/card_info.dart';
import 'package:resource_data/ygo_card_deck_exception.dart';

import 'pack.dart';

/// YGOPRODeck 卡包 API 客户端（卡包列表与卡包内卡片）。
///
/// 免费、无需鉴权；与 [YgoprodeckApiClient] 共用同一个 API v7 与卡片字段格式，
/// 卡片解析复用卡数据源的 [YgoprodeckApiClient.parseCard]。
class YgoprodeckPackApiClient {
  YgoprodeckPackApiClient({
    http.Client? client,
    this.baseUrl = 'https://db.ygoprodeck.com/api/v7',
    this.timeout = const Duration(seconds: 30),
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final String baseUrl;
  final Duration timeout;

  /// 拉取全部卡包（`cardsets.php`），按发行日期倒序、无日期的排在末尾。
  Future<List<YgoprodeckPack>> fetchPacks() async {
    final uri = Uri.parse('$baseUrl/cardsets.php');
    final http.Response response;
    try {
      response = await _client.get(uri).timeout(timeout);
    } catch (e) {
      throw _mapError(e);
    }
    _ensureSuccess(response);
    final decoded = jsonDecode(response.body);
    if (decoded is! List) return const [];
    final packs = decoded
        .whereType<Map<String, dynamic>>()
        .map(YgoprodeckPack.parse)
        .whereType<YgoprodeckPack>()
        .toList();
    packs.sort((a, b) {
      final aDate = a.releaseDate;
      final bDate = b.releaseDate;
      if (aDate != bDate) {
        if (aDate == null) return 1;
        if (bDate == null) return -1;
        final byDate = bDate.compareTo(aDate);
        if (byDate != 0) return byDate;
      }
      return a.name.compareTo(b.name);
    });
    return packs;
  }

  /// 拉取指定卡包内的卡片（按卡包全名精确匹配）。
  Future<List<CardInfo>> fetchPackCards(String packName) async {
    final trimmed = packName.trim();
    if (trimmed.isEmpty) return const [];
    final data = await _get({'cardset': trimmed});
    return data
        .map(YgoprodeckApiClient.parseCard)
        .whereType<CardInfo>()
        .toList();
  }

  Future<List<Map<String, dynamic>>> _get(Map<String, String> params) async {
    final uri = Uri.parse(
      '$baseUrl/cardinfo.php',
    ).replace(queryParameters: params);
    final http.Response response;
    try {
      response = await _client.get(uri).timeout(timeout);
    } catch (e) {
      throw _mapError(e);
    }
    // YGOPRODeck 的"无结果"是 HTTP 400 + {"error": ...}
    if (response.statusCode == 400) return const [];
    _ensureSuccess(response);
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) return const [];
    final data = decoded['data'];
    if (data is! List) return const [];
    return data.whereType<Map<String, dynamic>>().toList();
  }

  void _ensureSuccess(http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) return;
    if (response.statusCode == 404) {
      throw YgoCardDeckException(
        type: YgoCardDeckErrorType.notFound,
        message: 'Not found',
        statusCode: response.statusCode,
      );
    }
    if (response.statusCode >= 500) {
      throw YgoCardDeckException(
        type: YgoCardDeckErrorType.serverError,
        message: 'Server error',
        statusCode: response.statusCode,
      );
    }
    throw YgoCardDeckException(
      type: YgoCardDeckErrorType.clientError,
      message: 'HTTP ${response.statusCode}',
      statusCode: response.statusCode,
    );
  }

  YgoCardDeckException _mapError(Object e) {
    if (e is YgoCardDeckException) return e;
    if (e is http.ClientException) {
      return YgoCardDeckException(
        type: YgoCardDeckErrorType.networkError,
        message: e.message,
        cause: e,
      );
    }
    return YgoCardDeckException(
      type: YgoCardDeckErrorType.unknown,
      message: e.toString(),
      cause: e,
    );
  }

  void dispose() => _client.close();
}
