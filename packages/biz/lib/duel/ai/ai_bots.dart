import 'dart:convert';

import 'package:flutter/services.dart';

/// 社区服 WindBot 对手条目（角色名 / 卡组标识 / 展示标签 / 卡表）。
///
/// 233、Koishi 等 srvpro 系服务端的 `/ai <角色名或卡组>` 命令用卡组标识
/// 定位 WindBot；列表由 `assets/ai_bots.json` 提供（同步自 windbot 的
/// bots.json 与对应 YDK，卡表用于等待室查看 AI 卡组）。
class AiBotInfo {
  const AiBotInfo({
    required this.name,
    required this.deck,
    required this.label,
    this.main = const [],
    this.extra = const [],
    this.side = const [],
  });

  final String name;

  /// `/ai` 命令使用的卡组标识（服务端内唯一）。
  final String deck;

  /// 面板展示用的中文标签。
  final String label;

  /// 主卡组 / 额外卡组 / 副卡组卡密（按 YDK 顺序，可能重复）。
  final List<int> main;
  final List<int> extra;
  final List<int> side;

  factory AiBotInfo.fromJson(Map<String, dynamic> json) => AiBotInfo(
    name: (json['name'] ?? '') as String,
    deck: (json['deck'] ?? '') as String,
    label: (json['label'] ?? '') as String,
    main: _intList(json['main']),
    extra: _intList(json['extra']),
    side: _intList(json['side']),
  );

  static List<int> _intList(Object? raw) => raw is List
      ? raw.whereType<num>().map((v) => v.toInt()).toList(growable: false)
      : const [];

  /// 把重复卡密聚合为「卡密 + 张数」，保留首次出现顺序。
  static List<({int code, int count})> groupCodes(List<int> codes) {
    final counts = <int, int>{};
    for (final code in codes) {
      counts[code] = (counts[code] ?? 0) + 1;
    }
    return [
      for (final entry in counts.entries) (code: entry.key, count: entry.value),
    ];
  }
}

/// 从包内资源加载 WindBot 目录（按 `packages/biz/assets/ai_bots.json`）。
Future<List<AiBotInfo>> loadAiBots() async {
  final raw = await rootBundle.loadString('packages/biz/assets/ai_bots.json');
  return parseAiBots(raw);
}

/// 解析 ai_bots.json 文本（测试与加载函数共用）。
List<AiBotInfo> parseAiBots(String raw) {
  final data = jsonDecode(raw) as Map<String, dynamic>;
  return (data['bots'] as List? ?? const [])
      .whereType<Map<String, dynamic>>()
      .map(AiBotInfo.fromJson)
      .where((bot) => bot.deck.isNotEmpty)
      .toList(growable: false);
}
