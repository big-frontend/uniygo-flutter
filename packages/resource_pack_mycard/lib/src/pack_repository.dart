import 'dart:io';

import 'pack.dart';

/// 卡包数据目录缺失或内容不完整。
class MycardPackDataException implements Exception {
  MycardPackDataException(this.message);

  final String message;

  @override
  String toString() => 'MycardPackDataException: $message';
}

/// mycard 卡包目录查询：合并 `pack/` 卡表与 `pack.db.sql` 逐卡明细。
///
/// - `pack/{发行日期} {卡包编号}.ydk`（以及 `{年份}-misc.ydk`）：每个文件是
///   一个卡包收录的卡片编号列表，决定「有哪些卡包、每个卡包有哪些卡」；
/// - `pack.db.sql`：每行 `(卡号, 卡位号, 卡包名, 稀有度, 发行日期)`，用于补全
///   卡包显示名、每张卡在该包内的卡位号与稀有度，并支持按卡反查卡包。
///
/// 首次 [ensureLoaded] 时把整个目录读入内存建立索引（约 1.6MB SQL + 422 个
/// 卡表），之后的查询都是纯内存操作；重复调用 [ensureLoaded] 复用同一次加载。
class MycardPackRepository {
  MycardPackRepository(this.dataDir);

  /// ygopro-card-list 目录（其下应有 `pack/` 与 `pack.db.sql`）。
  final String dataDir;

  /// 卡表子目录名。
  static const packDirName = 'pack';

  /// 逐卡明细 SQL 文件名。
  static const packDbFileName = 'pack.db.sql';

  Future<void>? _loading;

  List<MycardPack>? _packs;
  Map<String, MycardPack>? _byId;
  Map<int, List<MycardCardPack>>? _byCardCode;

  /// 是否已完成加载。
  bool get isLoaded => _packs != null;

  /// 确保数据已加载；目录缺失/损坏时抛 [MycardPackDataException]。
  Future<void> ensureLoaded() => _loading ??= _load();

  /// 全部卡包，按发行日期倒序（同日按 id 升序）。
  Future<List<MycardPack>> listPacks() async {
    await ensureLoaded();
    return _packs!;
  }

  /// 按 id（卡表文件名去掉 `.ydk`）取单个卡包。
  Future<MycardPack?> findById(String id) async {
    await ensureLoaded();
    return _byId![id];
  }

  /// 关键字过滤 + 分页。关键字匹配卡包名、编号、id 与发行日期（忽略大小写）。
  ///
  /// [page] 从 1 开始，[size] 为每页条数；返回当前页与命中总数。
  Future<({List<MycardPack> items, int total})> search({
    String keyword = '',
    int page = 1,
    int size = 20,
  }) async {
    final all = await listPacks();
    final key = keyword.trim().toLowerCase();
    final matched = key.isEmpty
        ? all
        : all.where((p) {
            return p.name.toLowerCase().contains(key) ||
                p.code.toLowerCase().contains(key) ||
                p.id.toLowerCase().contains(key) ||
                p.releaseDate.contains(key);
          }).toList();
    final total = matched.length;
    final safePage = page < 1 ? 1 : page;
    final safeSize = size < 1 ? 1 : size;
    final start = (safePage - 1) * safeSize;
    if (start >= total) return (items: const <MycardPack>[], total: total);
    final end = start + safeSize > total ? total : start + safeSize;
    return (items: matched.sublist(start, end), total: total);
  }

  /// 反查：收录了该卡片编号（passcode）的卡包记录，按发行日期倒序。
  Future<List<MycardCardPack>> packsOfCard(int cardCode) async {
    await ensureLoaded();
    return _byCardCode![cardCode] ?? const [];
  }

  // ── 加载 ────────────────────────────────────────────────────────────

  Future<void> _load() async {
    final packDir = Directory('$dataDir/$packDirName');
    final sqlFile = File('$dataDir/$packDbFileName');
    if (!packDir.existsSync() || !sqlFile.existsSync()) {
      throw MycardPackDataException(
        '卡包数据目录不完整: $dataDir（需要 $packDirName/ 与 $packDbFileName）',
      );
    }

    final rows = _parsePackDb(await sqlFile.readAsString());
    final rowsByKey = <String, List<_PackRow>>{};
    final rowsByPrefix = <String, List<_PackRow>>{};
    for (final row in rows) {
      (rowsByKey['${row.prefix}|${row.date}'] ??= []).add(row);
      (rowsByPrefix[row.prefix] ??= []).add(row);
    }

    // 1) 卡表 → 卡包实体（名称/卡位号/稀有度取自 SQL 匹配行）。
    final packs = <MycardPack>[];
    final packIdByKey = <String, String>{}; // "$prefix|$date" → pack.id
    await for (final entity in packDir.list()) {
      if (entity is! File || !entity.path.toLowerCase().endsWith('.ydk')) {
        continue;
      }
      final fileName = entity.uri.pathSegments.last;
      final parsed = _parsePackFileName(fileName);
      if (parsed == null) continue;
      final packId = fileName.substring(0, fileName.length - 4);
      final exact = rowsByKey['${parsed.code}|${parsed.date}'];
      final prefixRows = rowsByPrefix[parsed.code];
      final matched = (exact != null && exact.isNotEmpty)
          ? exact
          : (prefixRows ?? const <_PackRow>[]);
      final rowsByCard = <int, _PackRow>{};
      for (final row in matched) {
        rowsByCard.putIfAbsent(row.cardCode, () => row);
      }
      final codes = _parseYdk(await entity.readAsString());
      final cards = <MycardPackCard>[
        for (final code in codes)
          MycardPackCard(
            code: code,
            setCode: rowsByCard[code]?.setCode,
            rarity: rowsByCard[code]?.rarity,
          ),
      ];
      packs.add(
        MycardPack(
          id: packId,
          code: parsed.code,
          name: _packName(matched, parsed.code),
          releaseDate: parsed.date,
          cards: cards,
        ),
      );
      packIdByKey['${parsed.code}|${parsed.date}'] = packId;
    }

    packs.sort((a, b) {
      final byDate = b.releaseDate.compareTo(a.releaseDate);
      return byDate != 0 ? byDate : a.id.compareTo(b.id);
    });

    // 2) 逐卡明细 → 按卡号反查索引（挂上对应卡包 id，按日期倒序/卡位号升序）。
    final byCardCode = <int, List<MycardCardPack>>{};
    for (final row in rows) {
      (byCardCode[row.cardCode] ??= []).add(
        MycardCardPack(
          cardCode: row.cardCode,
          setCode: row.setCode,
          packName: row.packName,
          rarity: row.rarity,
          releaseDate: row.date,
          packId: packIdByKey['${row.prefix}|${row.date}'],
        ),
      );
    }
    byCardCode.forEach((_, list) {
      list.sort((a, b) {
        final byDate = b.releaseDate.compareTo(a.releaseDate);
        return byDate != 0 ? byDate : a.setCode.compareTo(b.setCode);
      });
    });

    _packs = List.unmodifiable(packs);
    _byId = {for (final p in packs) p.id: p};
    _byCardCode = byCardCode;
  }

  /// 解析卡表文件名：`2024-01-27 LEDE.ydk` → (date, LEDE)；
  /// `2005-misc.ydk` → (2005, misc)。不符合约定返回 null。
  static ({String date, String code})? _parsePackFileName(String fileName) {
    final stem = fileName.substring(0, fileName.length - 4);
    final fullDate = RegExp(r'^(\d{4}-\d{2}-\d{2}) (.+)$').firstMatch(stem);
    if (fullDate != null) {
      return (date: fullDate.group(1)!, code: fullDate.group(2)!);
    }
    final yearOnly = RegExp(r'^(\d{4})-(.+)$').firstMatch(stem);
    if (yearOnly != null) {
      return (date: yearOnly.group(1)!, code: yearOnly.group(2)!);
    }
    return null;
  }

  /// 解析 `.ydk` 卡表：只取行首数字（卡号），跳过注释/空行/分段标记。
  /// 上游个别文件行尾不带换行或带 `#created by ...` 注释粘连，用行首数字规避。
  static List<int> _parseYdk(String content) {
    final codes = <int>[];
    for (final raw in content.split('\n')) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      final m = RegExp(r'^(\d+)').firstMatch(line);
      if (m == null) continue;
      final code = int.tryParse(m.group(1)!);
      if (code != null && code > 0) codes.add(code);
    }
    return codes;
  }

  static final RegExp _rowPattern = RegExp(
    r"^INSERT INTO pack VALUES\((\d+),'((?:[^']|'')*)','((?:[^']|'')*)',"
    r"'((?:[^']|'')*)','((?:[^']|'')*)'\);$",
  );

  static List<_PackRow> _parsePackDb(String sql) {
    final rows = <_PackRow>[];
    for (final raw in sql.split('\n')) {
      final line = raw.trim();
      if (!line.startsWith('INSERT INTO pack')) continue;
      final m = _rowPattern.firstMatch(line);
      if (m == null) continue;
      final cardCode = int.tryParse(m.group(1)!);
      if (cardCode == null) continue;
      rows.add(
        _PackRow(
          cardCode: cardCode,
          setCode: m.group(2)!,
          packName: _unescape(m.group(3)!),
          rarity: _unescape(m.group(4)!),
          date: _unescape(m.group(5)!),
        ),
      );
    }
    return rows;
  }

  static String _unescape(String value) => value.replaceAll("''", "'");

  /// 取匹配行里出现次数最多的包名；无记录时回退为卡包编号。
  static String _packName(List<_PackRow> rows, String code) {
    if (rows.isEmpty) return code;
    final counts = <String, int>{};
    for (final row in rows) {
      counts[row.packName] = (counts[row.packName] ?? 0) + 1;
    }
    var best = rows.first.packName;
    var bestCount = 0;
    counts.forEach((name, count) {
      if (count > bestCount) {
        bestCount = count;
        best = name;
      }
    });
    return best;
  }
}

/// `pack.db.sql` 的一行：某张卡在某次发行中的收录记录。
class _PackRow {
  _PackRow({
    required this.cardCode,
    required this.setCode,
    required this.packName,
    required this.rarity,
    required this.date,
  });

  final int cardCode;

  /// 卡位号（如 `DUAD-JP059`）；无 `-` 时为纯数字（如 `4138`）。
  final String setCode;
  final String packName;
  final String rarity;
  final String date;

  /// 卡位号前缀（如 `DUAD`、`4138`），对应卡表文件名里的卡包编号。
  String get prefix {
    final i = setCode.indexOf('-');
    return i <= 0 ? setCode : setCode.substring(0, i);
  }
}
