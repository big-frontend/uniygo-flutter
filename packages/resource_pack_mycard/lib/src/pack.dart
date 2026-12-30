/// 卡包与卡包内卡片的模型（纯 Dart，可同时用于服务端与 Flutter 客户端）。
library;

/// 卡包内的一张卡（卡表条目）。
class MycardPackCard {
  const MycardPackCard({required this.code, this.setCode, this.rarity});

  /// 卡片编号（passcode，如 2333466）。
  final int code;

  /// 该卡在此卡包内的卡位号（如 `LEDE-JP001`）；无明细记录时为空。
  final String? setCode;

  /// 稀有度（如 `SR,SE`、`N,P`）；无明细记录时为空。
  final String? rarity;

  Map<String, dynamic> toJson() => {
    'code': code,
    'setCode': ?setCode,
    'rarity': ?rarity,
  };
}

/// 卡包（对应 `pack/` 下一个 `.ydk` 卡表）。
class MycardPack {
  const MycardPack({
    required this.id,
    required this.code,
    required this.name,
    required this.releaseDate,
    this.cards = const [],
  });

  /// 唯一键：卡表文件名去掉 `.ydk`，如 `2024-01-27 LEDE`、`2005-misc`。
  final String id;

  /// 卡包编号（文件名日期后的部分，如 `LEDE`、`JF13`、`misc`）。
  final String code;

  /// 卡包显示名：取自 `pack.db.sql` 的包名；无记录时回退为 [code]。
  final String name;

  /// 发行日期：卡表文件名前缀（`2024-01-27`；`misc` 包为年份 `2005`）。
  final String releaseDate;

  /// 卡表中的卡片（保持 `.ydk` 文件内顺序）。
  final List<MycardPackCard> cards;

  /// 卡包收录卡数。
  int get cardCount => cards.length;

  /// 列表用摘要（不带卡片明细）。
  Map<String, dynamic> toSummaryJson() => {
    'id': id,
    'code': code,
    'name': name,
    'releaseDate': releaseDate,
    'cardCount': cardCount,
  };

  /// 详情（含卡片明细）。
  Map<String, dynamic> toJson() => {
    ...toSummaryJson(),
    'cards': cards.map((c) => c.toJson()).toList(),
  };
}

/// 反向查询条目：某张卡在某次卡包发行中的收录记录（`pack.db.sql` 一行）。
class MycardCardPack {
  const MycardCardPack({
    required this.cardCode,
    required this.setCode,
    required this.packName,
    required this.rarity,
    required this.releaseDate,
    this.packId,
  });

  /// 卡片编号（passcode）。
  final int cardCode;

  /// 该卡在此次发行中的卡位号（如 `DUAD-JP059`）。
  final String setCode;

  /// 此次发行的卡包名（`pack.db.sql` 原文）。
  final String packName;

  /// 稀有度（如 `SR,SE`、`N,P`）。
  final String rarity;

  /// 发行日期（`yyyy-MM-dd`）。
  final String releaseDate;

  /// 能对应到 `pack/` 卡表时的卡包 id（见 [MycardPack.id]），否则为空。
  final String? packId;

  Map<String, dynamic> toJson() => {
    'packId': ?packId,
    'setCode': setCode,
    'packName': packName,
    'rarity': rarity,
    'releaseDate': releaseDate,
  };
}
