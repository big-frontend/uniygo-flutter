import 'package:applog/console.dart' as console;
import 'package:resource_data/env_config.dart';

import 'package:resource_data/lf_table.dart';

/// 正式环境禁限卡表缓存，按 hash 索引: hash → LfTable
Map<int, LfTable> lflistHashToTable = {};

/// 通过 hash 获取卡表名称。
String getLflistName(int hash) {
  if (hash == 0) return 'N/A';
  return lflistHashToTable[hash]?.name ?? '未知';
}

/// 通过 hash 获取完整的卡表对象。
LfTable? getLflist(int hash) => lflistHashToTable[hash];

/// 解析 lflist.conf 全文为 hash → LfTable，不改动全局缓存。
///
/// 文件格式：以 `!卡表名称` 开头的节，每节内含 `code limit` 条目行。
/// hash 值由 [LfTable.hash] 按 ygopro Banlist.Hash 算法自动计算。
Map<int, LfTable> parseLflistConfToMap(EnvType type,String content) {
  final tables = <int, LfTable>{};
  final lines = content.split('\n');
  String? currentName;
  final List<LfInfo> currentInfos = [];

  void commit(String name, List<LfInfo> infos) {
    final table = LfTable(
      name: name,
      lfInfos: {for (var info in infos) info.code: info},
    );
    tables[table.hash] = table;
  }

  for (final line in lines) {
    final trimmed = line.trim();
    if (trimmed.isEmpty || trimmed.startsWith('#')) continue;

    if (trimmed.startsWith('!')) {
      if (currentName != null && currentInfos.isNotEmpty) {
        commit(currentName, currentInfos);
      }
      currentName = trimmed.substring(1).trim();
      currentInfos.clear();
      continue;
    }

    // 解析条目行: "code limit [--comment]"
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length < 2) continue;
    final code = int.tryParse(parts[0]);
    final limit = int.tryParse(parts[1]);
    final name = parts.length > 2
        ? parts[2].replaceAll(RegExp(r'^--'), '')
        : '';
    if (code == null || limit == null) continue;
    currentInfos.add(LfInfo(code: code, limit: LfType.of(limit), name: name));
  }

  if (currentName != null && currentInfos.isNotEmpty) {
    commit(currentName, currentInfos);
  }

  console.log(
    '${type.name} 禁限卡表已加载: ${tables.length} 个卡表',
    name: 'DuelRoomStore',
    time: DateTime.now(),
  );
  return tables;
}

LfTable build(String name, Map<LfType, List<int>> codes) => LfTable(
  name: name,
  lfInfos: {
    for (final group in codes.entries)
      for (final code in group.value)
        code: LfInfo(code: code, limit: group.key, name: '#$code'),
  },
);
