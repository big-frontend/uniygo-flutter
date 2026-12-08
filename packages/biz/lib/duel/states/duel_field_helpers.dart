import 'package:duelink/duelink.dart';

/// 决斗场公共口径的**顶层纯函数**。
///
/// 这些函数原先挂在 duel_field_state.dart（聚合只读视图）里，但聚合类
/// 已经没有调用方；座位映射 / 提示卡码解析是多个模块共用的公共定义，
/// 留在聚合文件里会让「只想用 teamOfSeat」的模块被迫依赖整张聚合快照。
/// 拆出来之后：改聚合视图不再牵动这四个函数的使用方。

// ──────────────────────────────────────────
// 顶层纯函数（战场口径的公共定义）
// ──────────────────────────────────────────

/// MSG_SELECT_OPTION / MSG_HINT 的 description 值里可能携带卡密
/// （直接是卡密，或高 4 位标记 + 卡密），无法解析时返回 null。
int? cardCodeFromDescriptionValue(int value) {
  if (value <= 0) return null;
  if (value >= 1000000 && value <= 99999999) return value;
  final code = value >> 4;
  if (code < 1000000 || code > 99999999) return null;
  return code;
}

// ──────────────────────────────────────────
// Tag（双打）模式的座位 ↔ 引擎玩家映射
// ──────────────────────────────────────────

/// Tag 模式下座位所属队伍（ocgcore 约定：座位 0,2 = 队伍 0；座位 1,3 = 队伍 1）。
///
/// Tag 对局里引擎只有两个「玩家」（即两支队伍），服务器消息里的 player
/// 字段是队伍编号 0/1，与 4 个决斗座位号不一一对应，展示前需经此映射。
/// 1v1 下座位号只有 0/1，$pos % 2 == pos$，映射天然退化为恒等。
int teamOfSeat(int pos) => pos % 2;

/// [team] 队伍在 [players] 中的全部决斗座位（按座位号升序）。
///
/// 只统计决斗座位（pos 0..3）：观战位（pos==7）不参与队伍映射。
List<PlayerInfo> seatsOfTeam(int team, List<PlayerInfo> players) {
  final seats = players
      .where((p) => p.pos >= 0 && p.pos <= 3 && teamOfSeat(p.pos) == team)
      .toList(growable: false);
  seats.sort((a, b) => a.pos.compareTo(b.pos));
  return seats;
}

/// 一侧玩家名展示：tag 模式把同队队友名字用 " / " 连接（如 "A / B"），
/// 1v1 每队恰有一个座位，输出与旧的 $pos$ 精确匹配逻辑一致。
/// 该侧没有任何座位时返回 [fallback]。
String teamDisplayName(
  int team,
  List<PlayerInfo> players, {
  required String fallback,
}) {
  final names = seatsOfTeam(team, players).map((p) => p.name);
  if (names.isEmpty) return fallback;
  return names.join(' / ');
}
