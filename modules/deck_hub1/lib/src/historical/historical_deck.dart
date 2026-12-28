import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:resource_data/deck_info.dart';
import 'package:resource_deck_mycard/ygo_deck_mycard.dart' show parseYdk;

/// 历代卡组归档，目录位于 resource_deck_mycard 包的 assets 下。
enum HistoricalDeckCategory {
  champion('champions', '冠亚季军卡组', '冠军'),
  environment408('env408', '408 环境', '408');

  const HistoricalDeckCategory(this.directory, this.label, this.badge);

  final String directory;
  final String label;
  final String badge;
}

/// 世界赛名次，按文件名中的 `_1st` / `_2nd` / `_3rd` 识别，缺省视为冠军。
enum HistoricalDeckRank {
  champion('1st', '冠军'),
  runnerUp('2nd', '亚军'),
  third('3rd', '季军');

  const HistoricalDeckRank(this.code, this.label);

  final String code;
  final String label;

  static HistoricalDeckRank fromCode(String? code) =>
      values.firstWhere((rank) => rank.code == code, orElse: () => champion);

  static HistoricalDeckRank fromFileName(String fileName) =>
      fromCode(championFilePattern.firstMatch(fileName)?.group(2));
}

/// 世界赛归档文件名：`2003_WCS` 或 `2024_WCS_2nd_Mark_Solis`。
final championFilePattern = RegExp(
  r'^(\d{4})_WCS(?:_(1st|2nd|3rd)(?:_(.+))?)?$',
);

/// 408 环境归档的子分组，按文件名 `日期_分组_标题` 的第二段识别。
enum Environment408Group {
  popular('人气卡组'),
  classic('经典卡组'),
  competitive('竞技卡组');

  const Environment408Group(this.label);

  final String label;

  static Environment408Group? fromFileName(String fileName) {
    final base = fileName.replaceFirst(RegExp(r'^\d{4}-\d{2}-\d{2}_'), '');
    for (final group in values) {
      if (base.startsWith('${group.label}_')) return group;
    }
    return null;
  }
}

class HistoricalDeck {
  const HistoricalDeck({
    required this.category,
    required this.fileName,
    required this.deck,
    this.group,
    this.rank,
  });

  final HistoricalDeckCategory category;
  final String fileName;
  final DeckInfo deck;

  /// 仅 408 环境分类有值；文件名前缀不匹配时为空。
  final Environment408Group? group;

  /// 仅冠亚季军分类有值；未标注名次时为冠军。
  final HistoricalDeckRank? rank;

  String get name => deck.deckName;
  String get readOnlyLabel => '${category.label} · 只读';

  /// 卡片角标文案：冠亚季军用名次，408 卡组用子分组名，兜底用分类角标。
  String get badge => category == HistoricalDeckCategory.champion
      ? (rank ?? HistoricalDeckRank.champion).label
      : group?.label ?? category.badge;
}

/// 从文件名推导展示名：`2003_WCS` → `2003 世界冠军`，
/// `2024_WCS_2nd_Mark_Solis` → `2024 世界亚军 · Mark Solis`，
/// `2026-10-14_人气卡组_入门预组_不死族` → `人气卡组 · 入门预组 · 不死族`。
String historicalDeckName(HistoricalDeckCategory category, String fileName) {
  switch (category) {
    case HistoricalDeckCategory.champion:
      final match = championFilePattern.firstMatch(fileName);
      if (match == null) return fileName.replaceAll('_', ' ');
      final year = match.group(1)!;
      if (match.group(2) == null) return '$year 世界冠军';
      final label = HistoricalDeckRank.fromCode(match.group(2)).label;
      final player = match.group(3)?.replaceAll('_', ' ');
      return player == null ? '$year 世界$label' : '$year 世界$label · $player';
    case HistoricalDeckCategory.environment408:
      final base = fileName.replaceFirst(RegExp(r'^\d{4}-\d{2}-\d{2}_'), '');
      return base.replaceAll('_', ' · ');
  }
}

/// 读取 assets 中的历代卡组 YDK，收录范围由资源清单决定。
class HistoricalDeckArchive {
  static const _root = 'packages/resource_deck_mycard/assets';

  static Future<List<HistoricalDeck>> load() async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final assets = manifest.listAssets();
    final env408Names = await _loadEnv408DisplayNames();
    final decks = <HistoricalDeck>[];
    for (final category in HistoricalDeckCategory.values) {
      final prefix = '$_root/${category.directory}/';
      final entries =
          assets.where((a) => a.startsWith(prefix) && a.endsWith('.ydk')).map((
            path,
          ) {
            final physical = path.substring(
              prefix.length,
              path.length - '.ydk'.length,
            );
            final fileName = category == HistoricalDeckCategory.environment408
                ? (env408Names[physical] ?? physical)
                : physical;
            return (path: path, fileName: fileName);
          }).toList()..sort((a, b) => a.fileName.compareTo(b.fileName));
      for (final entry in entries) {
        final fileName = entry.fileName;
        final deck = parseYdk(
          await rootBundle.loadString(entry.path),
          historicalDeckName(category, fileName),
        )..isBuiltin = true;
        decks.add(
          HistoricalDeck(
            category: category,
            fileName: fileName,
            deck: deck,
            group: category == HistoricalDeckCategory.environment408
                ? Environment408Group.fromFileName(fileName)
                : null,
            rank: category == HistoricalDeckCategory.champion
                ? HistoricalDeckRank.fromFileName(fileName)
                : null,
          ),
        );
      }
    }
    return decks;
  }

  /// env408 物理文件已改名为短英文 ID，展示标题记录在 sources.json 的 displayName。
  static Future<Map<String, String>> _loadEnv408DisplayNames() async {
    try {
      final raw = await rootBundle.loadString(
        '$_root/${HistoricalDeckCategory.environment408.directory}/sources.json',
      );
      final entries = jsonDecode(raw) as List<dynamic>;
      return {
        for (final entry in entries.cast<Map<String, dynamic>>())
          if (entry['file'] is String && entry['displayName'] is String)
            (entry['file'] as String).replaceFirst(RegExp(r'\.ydk$'), ''):
                entry['displayName'] as String,
      };
    } catch (_) {
      return const {};
    }
  }
}
