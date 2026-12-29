import 'package:resource_data/card_info.dart';
import 'package:resource_data/lf_table.dart';

/// 卡组校验器
///
/// 负责在客户端侧校验卡组是否合规：
/// - 基础规则：主卡组 40-60 张、额外 0-15 张、副卡组 0-15 张
/// - 同名卡规则：同一卡牌（含别名）最多 3 张
/// - 禁限卡表规则：禁止/限制/准限制卡的持有数量
class DeckValidator {
  final Map<int, LfInfo> lfInfos;

  const DeckValidator({required this.lfInfos});

  /// 校验卡组，收集所有违规项返回。
  List<String> validate(
    List<CardInfo> main,
    List<CardInfo> extra,
    List<CardInfo> side,
  ) {
    final errors = <String>[];
    final analysis = _analyze([...main, ...extra, ...side]);

    // ── 1. 基础卡组数量规则 ──
    if (main.length < 40) {
      errors.add('主卡组不足 40 张（当前 ${main.length} 张）');
    }
    if (main.length > 60) {
      errors.add('主卡组超过 60 张（当前 ${main.length} 张）');
    }
    if (extra.length > 15) {
      errors.add('额外卡组超过 15 张（当前 ${extra.length} 张）');
    }
    if (side.length > 15) {
      errors.add('副卡组超过 15 张（当前 ${side.length} 张）');
    }

    // ── 2. 同名卡规则 ──
    for (final entry in analysis.countMap.entries) {
      if (entry.value > 3) {
        final label = _labelOf(analysis.nameMap, entry.key);
        errors.add('$label 超过 3 张（当前${entry.value}张）');
      }
    }

    // ── 3. 禁限卡表规则 ──
    if (lfInfos.isNotEmpty) {
      for (final entry in analysis.countMap.entries) {
        final canonical = entry.key;
        final count = entry.value;
        final lfTable = lfInfos[canonical];
        if (lfTable == null) continue;

        final label = _labelOf(analysis.nameMap, canonical);
        switch (lfTable.limit) {
          case LfType.forbidden:
            if (count >= 1) {
              errors.add('$label 是禁止卡');
            }
            break;
          case LfType.limited:
            if (count > 1) {
              errors.add('$label 是限制卡（最多1张，当前$count张）');
            }
            break;
          case LfType.semiLimited:
            if (count > 2) {
              errors.add('$label 是准限制卡（最多2张，当前$count张）');
            }
            break;
          case LfType.unlimited:
            break;
        }
      }
    }

    return errors;
  }

  /// 统计需要移除的不合规卡牌张数（按副本数）。
  ///
  /// 同一种卡同时触发同名规则与禁限规则时取两者中需要移除的较大值，
  /// 不重复计同一批卡；仅结构数量错误（如主卡组 39 张）不算卡牌违规。
  int countInvalidCards(
    List<CardInfo> main,
    List<CardInfo> extra,
    List<CardInfo> side,
  ) {
    final analysis = _analyze([...main, ...extra, ...side]);
    var total = 0;
    for (final entry in analysis.countMap.entries) {
      final count = entry.value;
      final sameNameExcess = count > 3 ? count - 3 : 0;
      var banExcess = 0;
      final lfTable = lfInfos[entry.key];
      if (lfTable != null) {
        switch (lfTable.limit) {
          case LfType.forbidden:
            banExcess = count;
            break;
          case LfType.limited:
            banExcess = count > 1 ? count - 1 : 0;
            break;
          case LfType.semiLimited:
            banExcess = count > 2 ? count - 2 : 0;
            break;
          case LfType.unlimited:
            break;
        }
      }
      total += sameNameExcess > banExcess ? sameNameExcess : banExcess;
    }
    return total;
  }

  _DeckAnalysis _analyze(List<CardInfo> allCards) {
    final aliases = <int, int>{};
    for (final card in allCards) {
      if (card.alias != 0) aliases[card.code] = card.alias;
    }

    int resolveCode(int code) {
      final alias = aliases[code];
      return alias != null && alias != 0 ? alias : code;
    }

    final nameMap = <int, String>{};
    final countMap = <int, int>{};
    for (final card in allCards) {
      final canonical = resolveCode(card.code);
      countMap[canonical] = (countMap[canonical] ?? 0) + 1;
      if (card.name.isNotEmpty) {
        nameMap.putIfAbsent(canonical, () => card.name);
      }
    }
    return _DeckAnalysis(countMap: countMap, nameMap: nameMap);
  }

  String _labelOf(Map<int, String> nameMap, int canonical) {
    final name = nameMap[canonical];
    return name != null && name.isNotEmpty ? name : '$canonical';
  }
}

class _DeckAnalysis {
  const _DeckAnalysis({required this.countMap, required this.nameMap});

  final Map<int, int> countMap;
  final Map<int, String> nameMap;
}
