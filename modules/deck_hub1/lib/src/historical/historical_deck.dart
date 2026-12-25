import 'package:flutter/services.dart';
import 'package:resource_data/deck_info.dart';
import 'package:resource_deck_mycard/ygo_deck_mycard.dart' show parseYdk;

/// 历代卡组归档，目录位于 resource_deck_mycard 包的 assets 下。
enum HistoricalDeckCategory {
  champion('历年冠军卡组', '冠军卡组', '冠军'),
  environment408('历年408环境卡组', '408 环境', '408');

  const HistoricalDeckCategory(this.directory, this.label, this.badge);

  final String directory;
  final String label;
  final String badge;
}

class HistoricalDeck {
  const HistoricalDeck({
    required this.category,
    required this.fileName,
    required this.deck,
  });

  final HistoricalDeckCategory category;
  final String fileName;
  final DeckInfo deck;

  String get name => deck.deckName;
  String get readOnlyLabel => '${category.label} · 只读';
}

/// 从文件名推导展示名：`2003_WCS` → `2003 世界冠军`，
/// `2026-10-14_入门预组_不死族` → `入门预组 · 不死族`。
String historicalDeckName(HistoricalDeckCategory category, String fileName) {
  switch (category) {
    case HistoricalDeckCategory.champion:
      final year = RegExp(r'^\d{4}').firstMatch(fileName)?.group(0);
      return year == null ? fileName.replaceAll('_', ' ') : '$year 世界冠军';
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
    final decks = <HistoricalDeck>[];
    for (final category in HistoricalDeckCategory.values) {
      final prefix = '$_root/${category.directory}/';
      final paths =
          assets
              .where((a) => a.startsWith(prefix) && a.endsWith('.ydk'))
              .toList()
            ..sort();
      for (final path in paths) {
        final fileName = path.substring(
          prefix.length,
          path.length - '.ydk'.length,
        );
        final deck = parseYdk(
          await rootBundle.loadString(path),
          historicalDeckName(category, fileName),
        )..isBuiltin = true;
        decks.add(
          HistoricalDeck(category: category, fileName: fileName, deck: deck),
        );
      }
    }
    return decks;
  }
}
