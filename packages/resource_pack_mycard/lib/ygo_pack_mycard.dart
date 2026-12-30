/// mycard 卡包数据包，数据来自 `vendor/ygopro-card-list` 子模块。
///
/// 子模块提供 `pack/` 下的卡包卡表 `.ydk`（`发行日期 卡包编号.ydk` 与
/// `年份-misc.ydk`）以及 `pack.db.sql`（卡号→卡包名/稀有度/日期）。
///
/// 对外提供 [MycardPackRepository]：加载目录后可按 id/关键字查询卡包、
/// 查看卡包内卡片（含卡位号与稀有度）、按卡号反查收录卡包。纯 Dart 实现，
/// 不依赖 Flutter，服务端与桌面端共用。
library;

export 'src/pack.dart' show MycardPack, MycardPackCard, MycardCardPack;
export 'src/pack_repository.dart'
    show MycardPackRepository, MycardPackDataException;
