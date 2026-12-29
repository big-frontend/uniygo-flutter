import 'dart:convert';

import 'package:applog/console.dart' as console;
import 'package:http/http.dart' as http;
import 'package:resource_data/env_config.dart';
import 'package:resource_data/ygo_data.dart';

import 'deck_validator.dart';
import 'env1103.dart';
import 'env1209.dart';
import 'parse_lf_table.dart';

/// 预发与正式服共用序号，怀旧环境各自独立。
EnvType _normalizeEnvType(EnvType type) =>
    type == EnvType.staging ? EnvType.production : type;

final _tables = <EnvType, Map<int, LfTable>>{
  EnvType.production: lflistHashToTable,
  EnvType.env408: {},
  EnvType.env1103: Map<int, LfTable>.unmodifiable({env1103.hash: env1103}),
  EnvType.env1209: Map<int, LfTable>.unmodifiable({env1209.hash: env1209}),
};

Map<int, LfTable> _tablesFor(EnvType type) => _tables[_normalizeEnvType(type)]!;

void _installBanlists(http.Response response, EnvType type) {
  final target = _tablesFor(type);
  final previous = Map<int, LfTable>.of(target);
  try {
    final parsed = parseLflistConfToMap(type, utf8.decode(response.bodyBytes));
    if (parsed.isEmpty) {
      throw const FormatException('No banlists found');
    }
    target
      ..clear()
      ..addAll(parsed);
  } catch (_) {
    target
      ..clear()
      ..addAll(previous);
    rethrow;
  }
}

final Map<EnvType, Future<Map<int, LfTable>>> _fetchInFlight = {};

class BanlistService extends IBanlistService {
  bool get isLoaded => lflistHashToTable.isNotEmpty;

  @override
  ({List<String> errors, int invalidCards})? validateDeck(
    List<CardInfo> main,
    List<CardInfo> extra,
    List<CardInfo> side,
    int lfTableHash,
  ) {
    // 卡牌资料缺失（type == 0 占位）时无法可靠判断别名等规则，跳过本地校验。
    if ([...main, ...extra, ...side].any((card) => card.type == 0)) {
      return null;
    }
    final lfTable = lfTableHash == 0 ? null : getLfTable(lfTableHash);
    final validator = DeckValidator(lfInfos: lfTable?.lfInfos ?? const {});
    return (
      errors: validator.validate(main, extra, side),
      invalidCards: validator.countInvalidCards(main, extra, side),
    );
  }

  @override
  Map<int, LfTable> getAllLfTable({EnvType type = EnvType.production}) {
    return _tablesFor(type);
  }

  @override
  LfTable? getLfTable(int hash) {
    for (final tables in _tables.values) {
      final table = tables[hash];
      if (table != null) return table;
    }
    return null;
  }

  @override
  Future<Map<int, LfTable>> fetchBanlists(EnvConfig config) {
    final type = _normalizeEnvType(config.type);
    final target = _tablesFor(type);
    if (target.isNotEmpty) {
      return Future.value(target);
    }
    final existing = _fetchInFlight[type];
    if (existing != null) return existing;
    final future = _downloadBanlists(config, type);
    _fetchInFlight[type] = future;
    return future.whenComplete(() {
      if (identical(_fetchInFlight[type], future)) {
        _fetchInFlight.remove(type);
      }
    });
  }

  Future<Map<int, LfTable>> _downloadBanlists(
    EnvConfig config,
    EnvType type,
  ) async {
    try {
      console.log(
        '${config.type.name} 加载禁限卡表中... ',
        name: 'DuelRoomStore',
        time: DateTime.now(),
      );
      final url = config.lflistUrl;
      if (url == null) throw StateError('缺少 ${type.name} 禁限表下载地址');
      final response = await http.get(Uri.parse(url));
      if (response.statusCode != 200) {
        throw Exception('HTTP ${response.statusCode}');
      }
      _installBanlists(response, type);
      return _tablesFor(type);
    } catch (e) {
      console.log('${config.type.name} 加载禁限卡表失败: $e', name: 'DuelRoomStore');
      rethrow;
    }
  }
}
