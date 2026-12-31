import 'package:resource_data/env_config.dart';
import 'package:resource_data/lf_table.dart';

/// 卡池环境：决定禁限卡表来源与卡池范围。
///
/// - [ocg] / [tcg]：共用正式环境的 lflist（同一文件内含 OCG 与 TCG 两套卡表）。
/// - [env408]：408 环境的 lflist，其「禁止」项同时承担「408 卡池外」的职责，
///   因此 408 下按禁止项过滤卡池，只列 408 可用卡。

enum CardPoolEnv {
  ocg('OCG'),
  tcg('TCG'),
  env408('408'),
  env1103('1103'),
  env1209('1209');

  const CardPoolEnv(this.label);

  final String label;

  EnvConfig get config => switch (this) {
    ocg || tcg => EnvConfig.production,
    env408 => EnvConfig.env408,
    env1103 => EnvConfig.env1103,
    env1209 => EnvConfig.env1209,
  };

  /// 怀旧卡池隐藏各自卡表中的禁止卡。
  bool get hideForbidden => switch (this) {
    env408 || env1103 || env1209 => true,
    ocg || tcg => false,
  };

  String get editorLabel => switch (this) {
    ocg || tcg => label,
    _ => '$label 环境',
  };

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

  /// OCG、TCG 共用一份文件，按表名区分，按年月日数值倒序。
  List<LfTable> tablesFor(Iterable<LfTable> tables) {
    final list = tables
        .where(
          (table) => table.name.toUpperCase().contains('TCG') == (this == tcg),
        )
        .toList();
    list.sort(
      (a, b) => (_dateKey(b.name) ?? -1).compareTo(_dateKey(a.name) ?? -1),
    );
    return list;
  }
}
