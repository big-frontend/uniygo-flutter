/// YGOPRODeck 卡包条目，对应 `cardsets.php` 返回的一项。
class YgoprodeckPack {
  const YgoprodeckPack({
    required this.name,
    required this.code,
    required this.cardCount,
    this.releaseDate,
    this.imageUrl,
  });

  /// 卡包全名，用作 `cardinfo.php?cardset=` 的精确查询键。
  final String name;

  /// 卡包编号，如 `YS15`、`DUNE`。
  final String code;

  /// 卡包收录卡数。
  final int cardCount;

  /// TCG 发行日期（`yyyy-MM-dd`），来源缺失时为空。
  final String? releaseDate;

  /// 卡包封面图，来源缺失时为空。
  final String? imageUrl;

  /// 缺卡包名或编号时返回 null，避免把坏数据带进列表。
  static YgoprodeckPack? parse(Map<String, dynamic> json) {
    final name = json['set_name'];
    final code = json['set_code'];
    if (name is! String || name.isEmpty || code is! String || code.isEmpty) {
      return null;
    }
    final count = json['num_of_cards'];
    final date = json['tcg_date'];
    final image = json['set_image'];
    return YgoprodeckPack(
      name: name,
      code: code,
      cardCount: count is int ? count : 0,
      releaseDate: date is String && date.isNotEmpty ? date : null,
      imageUrl: image is String && image.isNotEmpty ? image : null,
    );
  }
}
