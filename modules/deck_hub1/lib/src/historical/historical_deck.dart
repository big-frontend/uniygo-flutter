import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:resource_data/deck_info.dart';
import 'package:resource_deck_mycard/ygo_deck_mycard.dart' show parseYdk;

/// 历代卡组归档，目录位于 resource_deck_mycard 包的 assets 下。
enum HistoricalDeckCategory {
  champion('champions', '冠亚季军卡组', '冠军'),
  environment408('env408', '408 环境', '408'),
  environment1103('env1103', '1103 环境', '1103'),
  environment1209('env1209', '1209 环境', '1209'),
  character('characters', '角色卡组', '角色');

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

/// 环境归档的子分组，按文件名 `日期_分组_标题` 的第二段识别。
enum EnvironmentDeckGroup {
  popular('人气卡组'),
  classic('经典卡组'),
  competitive('竞技卡组');

  const EnvironmentDeckGroup(this.label);

  final String label;

  static EnvironmentDeckGroup? fromFileName(String fileName) {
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

  /// 仅环境分类有值；文件名前缀不匹配时为空。
  final EnvironmentDeckGroup? group;

  /// 仅冠亚季军分类有值；未标注名次时为冠军。
  final HistoricalDeckRank? rank;

  static const characterEnvironments = [
    HistoricalDeckCategory.environment408,
    HistoricalDeckCategory.environment1103,
    HistoricalDeckCategory.environment1209,
  ];

  HistoricalDeckCategory? get characterEnvironment =>
      category == HistoricalDeckCategory.character
      ? characterEnvironments.firstWhere(
          (env) => fileName.startsWith('${env.label}_'),
        )
      : null;

  String get name => deck.deckName;
  String get readOnlyLabel => '${category.label} · 只读';

  /// 卡片角标文案：冠亚季军用名次，环境卡组用子分组名，兜底用分类角标。
  String get badge => category == HistoricalDeckCategory.champion
      ? (rank ?? HistoricalDeckRank.champion).label
      : characterEnvironment?.badge ?? group?.label ?? category.badge;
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
    case HistoricalDeckCategory.character:
    case HistoricalDeckCategory.environment408:
    case HistoricalDeckCategory.environment1103:
    case HistoricalDeckCategory.environment1209:
      final base = fileName.replaceFirst(RegExp(r'^\d{4}-\d{2}-\d{2}_'), '');
      return base.replaceAll('_', ' · ');
  }
}

/// 读取 assets 中的历代卡组 YDK，收录范围由资源清单决定。
class HistoricalDeckArchive {
  static const _root = 'packages/resource_deck_mycard/assets';

  static Future<List<HistoricalDeck>> load({
    HistoricalDeckCategory? only,
  }) async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final assets = manifest.listAssets();
    final decks = <HistoricalDeck>[];
    for (final category in HistoricalDeckCategory.values) {
      if (only != null && category != only) continue;
      final prefix = '$_root/${category.directory}/';
      final names = category == HistoricalDeckCategory.champion
          ? const <String, String>{}
          : await _loadDisplayNames(prefix);
      final entries =
          assets.where((a) => a.startsWith(prefix) && a.endsWith('.ydk')).map((
            path,
          ) {
            final physical = path.substring(
              prefix.length,
              path.length - '.ydk'.length,
            );
            final fileName = names[physical] ?? physical;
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
            group: category != HistoricalDeckCategory.champion
                ? EnvironmentDeckGroup.fromFileName(fileName)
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

  /// 英文文件名对应的中文标题由各环境的资源清单提供。
  static Future<Map<String, String>> _loadDisplayNames(String prefix) async {
    final raw = await rootBundle.loadString('${prefix}sources.json');
    final entries = jsonDecode(raw) as List<dynamic>;
    return {
      for (final entry in entries.cast<Map<String, dynamic>>())
        (entry['file'] as String).replaceFirst(RegExp(r'\.ydk$'), ''):
            entry['displayName'] as String,
    };
  }
}
