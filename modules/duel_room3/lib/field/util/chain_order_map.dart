/// 连锁序号 → 各显示目标 key 的映射（纯 Dart，不依赖 Flame，便于单测）。
///
/// 为什么 room3 要单独再造一份：room1 的 `buildChainOrderMaps` 把序号直接
/// 喂给 2D 卡槽组件，返回的 key 体系与组件层绑死；room3 的显示目标是 3D
/// 场景里的槽位 key（`controller_zone_sequence`）、手牌扇形下标与区域堆
/// label（`self_grave` / `opp_banish` …），和 room1 不共享组件，但共享
/// 同一套「连锁链 → 显示目标」的语义：序号从 1 起、后入链覆盖先入链。
/// 这里只保留这份纯函数骨架，让 3D 组件按自己已有的 key 查角标，而不是
/// 各自把连锁链再遍历一遍——遍历逻辑一散开，「同一槽位多次入链显示哪个
/// 序号」的结论就会三处漂移。
///
/// 三份映射的 key 空间互不重叠，消费方各取所需：
/// - 场上卡槽：`chainOrderByZoneKey`，key 与 3D 卡槽 key 同一套；
/// - 手牌栏：`chainOrderByHandSequence`，键是手牌下标（没有 controller 位）；
/// - 墓地/除外/额外卡组/卡组：`chainOrderByPileLabel`，区域堆是整堆一个
///   显示目标，用 label 而不是「堆里第几张」。
///
/// 同一显示目标多次入链时**后写覆盖**：连锁序号严格等于入链下标 + 1，
/// 所以后写的一定是更大的序号，也就是玩家最后看到的那枚 CL 角标。用赋值
/// 表达（而不是显式 Math.max）是因为入链顺序与序号同序，读代码时不必再
/// 推一遍单调性。
library;

import 'package:biz/duel/states/duel_chain_state.dart';
import 'package:biz/util/field_zone_key.dart' show zoneKeyOf;
import 'package:duelink/duelink.dart'
    show
        CARD_ZONE_DECK,
        CARD_ZONE_EXTRA,
        CARD_ZONE_FZONE,
        CARD_ZONE_GRAVE,
        CARD_ZONE_HAND,
        CARD_ZONE_REMOVED,
        CARD_ZONE_SZONE;

/// 场上卡槽 key（`controller_zone_sequence`）→ 连锁序号（1 起）。
///
/// 不按 zone 过滤：卡槽 key 自带 zone 位，手牌/区域堆的 link 落出来的 key
/// （如 `0_2_1`、`1_16_0`）与任何场上卡槽 key 都不会撞车，调用方拿自己
/// 已有的槽位 key 去查即可。若在这里判「哪些 zone 算场上」，就得把 3D
/// 布局的 zone 知识再抄一遍，两处不同步时角标只会静默消失、不会报错。
///
/// 场地魔法（FZONE）仍按 room1/room3 的既有约定归一化为魔陷区 5 号位：
/// 3D 布局里场地魔法卡本身就占 `*_8_5` 槽，不归一化的话这条连锁的角标
/// 永远查不到（桥接层与显示层共用这条归一化）。
/// 场上卡槽 key → 是否无效（与 [chainOrderByZoneKey] 同 key 空间）。
Map<String, bool> chainNegatedByZoneKey(List<ChainLink> chains) {
  final negated = <String, bool>{};
  for (var i = 0; i < chains.length; i++) {
    final link = chains[i];
    var zone = link.zone;
    var sequence = link.sequence;
    if ((zone & CARD_ZONE_FZONE) != 0) {
      zone = CARD_ZONE_SZONE;
      sequence = 5;
    }
    negated[zoneKeyOf(link.controller, zone, sequence)] =
        link.negated || link.disabled;
  }
  return negated;
}

Map<String, int> chainOrderByZoneKey(List<ChainLink?> chains) {
  final orderByKey = <String, int>{};
  for (var i = 0; i < chains.length; i++) {
    final link = chains[i];
    if (link == null) continue;
    var zone = link.zone;
    var sequence = link.sequence;
    if ((zone & CARD_ZONE_FZONE) != 0) {
      zone = CARD_ZONE_SZONE;
      sequence = 5;
    }
    orderByKey[zoneKeyOf(link.controller, zone, sequence)] = i + 1;
  }
  return orderByKey;
}

/// 手牌下标（sequence）→ 连锁序号（1 起），只收 [controller] 这一侧的手牌。
///
/// 手牌栏的下标是「扇形里的第几张」，两侧各自从 0 数，所以 key 里不能带
/// controller，侧别只能由参数固定——这也意味着调用方必须两侧各查一次
/// （`controller: 我` 与 `controller: 对手`）。对方从手牌发动同样要标 CL
/// （发动时连锁链对双方公开），因此这里**不按己方过滤**。
///
/// [myController] 不参与过滤，保留它是为了让调用点显式声明「我是哪一方」：
/// 手牌下标两侧同形，写错侧别不会报错只会标错牌，参数名能提醒调用方核对；
/// 同时它与 [chainOrderByPileLabel] 的参数组保持同形，调用处不必记两套。
Map<int, int> chainOrderByHandSequence(
  List<ChainLink?> chains, {
  required int controller,
  required int myController,
}) {
  final orderBySequence = <int, int>{};
  for (var i = 0; i < chains.length; i++) {
    final link = chains[i];
    if (link == null) continue;
    if (link.zone != CARD_ZONE_HAND) continue;
    if (link.controller != controller) continue;
    orderBySequence[link.sequence] = i + 1;
  }
  return orderBySequence;
}

/// 区域堆 label → 连锁序号（1 起）。
///
/// 墓地/除外/额外卡组/卡组在 3D 场地里是「整堆一个可点目标」，没有卡槽
/// 下标可标，所以用 `<self|opp>_<grave|banish|extra|deck>` 这类 label
/// 作为 key（与 `Field3DLayout` 的槽位 label 同一套命名）。归属只看
/// controller 是否等于 [myController]，因此镜像座位（myController=1）时
/// 前缀会自动对调，调用方不需要再写一遍座位翻转。
/// 手牌下标 → 是否无效（与 [chainOrderByHandSequence] 同 key 空间）。
Map<int, bool> chainNegatedByHandSequence(
  List<ChainLink> chains, {
  required int controller,
  required int myController,
}) {
  final negated = <int, bool>{};
  for (final link in chains) {
    if (link.zone != CARD_ZONE_HAND) continue;
    if (link.controller != controller) continue;
    negated[link.sequence] = link.negated || link.disabled;
  }
  return negated;
}

/// 区域堆 label → 是否无效（与 [chainOrderByPileLabel] 同 key 空间）。
Map<String, bool> chainNegatedByPileLabel(
  List<ChainLink> chains, {
  required int myController,
}) {
  final negated = <String, bool>{};
  for (final link in chains) {
    final side = link.controller == myController ? 'self' : 'opp';
    final String? label = switch (link.zone) {
      CARD_ZONE_DECK => '${side}_deck',
      CARD_ZONE_GRAVE => '${side}_grave',
      CARD_ZONE_REMOVED => '${side}_banish',
      CARD_ZONE_EXTRA => '${side}_extra',
      _ => null,
    };
    if (label != null) {
      negated[label] = link.negated || link.disabled;
    }
  }
  return negated;
}

Map<String, int> chainOrderByPileLabel(
  List<ChainLink?> chains, {
  required int myController,
}) {
  final orderByLabel = <String, int>{};
  for (var i = 0; i < chains.length; i++) {
    final link = chains[i];
    if (link == null) continue;
    final side = link.controller == myController ? 'self' : 'opp';
    // 用 switch 精确匹配而不是位与：区域堆在协议里是单一位（0x01/0x10/
    // 0x20/0x40），但连锁链上的 zone 是「位置」语义而非位掩码，位与会把
    // 组合值（如 0x30）误判成一个堆。
    final String? label = switch (link.zone) {
      CARD_ZONE_DECK => '${side}_deck',
      CARD_ZONE_GRAVE => '${side}_grave',
      CARD_ZONE_REMOVED => '${side}_banish',
      CARD_ZONE_EXTRA => '${side}_extra',
      _ => null,
    };
    if (label != null) orderByLabel[label] = i + 1;
  }
  return orderByLabel;
}

// ──────────────────────────────────────────
// 失败类型映射（与上面 bool 映射同 key 空间；bool 只表达「是否被无效」）
// ──────────────────────────────────────────

/// 场上卡槽 key → 失败类型（null / 不在链上不出现）。
Map<String, ChainFailure> chainFailureByZoneKey(List<ChainLink> chains) {
  final map = <String, ChainFailure>{};
  for (final link in chains) {
    final failure = link.failure;
    if (failure == null) continue;
    var zone = link.zone;
    var sequence = link.sequence;
    if ((zone & CARD_ZONE_FZONE) != 0) {
      zone = CARD_ZONE_SZONE;
      sequence = 5;
    }
    map[zoneKeyOf(link.controller, zone, sequence)] = failure;
  }
  return map;
}

/// 手牌下标 → 失败类型（只收 [controller] 这一侧的手牌）。
Map<int, ChainFailure> chainFailureByHandSequence(
  List<ChainLink> chains, {
  required int controller,
  required int myController,
}) {
  final map = <int, ChainFailure>{};
  for (final link in chains) {
    final failure = link.failure;
    if (failure == null) continue;
    if (link.zone != CARD_ZONE_HAND) continue;
    if (link.controller != controller) continue;
    map[link.sequence] = failure;
  }
  return map;
}

/// 区域堆 label → 失败类型。
Map<String, ChainFailure> chainFailureByPileLabel(
  List<ChainLink> chains, {
  required int myController,
}) {
  final map = <String, ChainFailure>{};
  for (final link in chains) {
    final failure = link.failure;
    if (failure == null) continue;
    final side = link.controller == myController ? 'self' : 'opp';
    final String? label = switch (link.zone) {
      CARD_ZONE_DECK => '${side}_deck',
      CARD_ZONE_GRAVE => '${side}_grave',
      CARD_ZONE_REMOVED => '${side}_banish',
      CARD_ZONE_EXTRA => '${side}_extra',
      _ => null,
    };
    if (label != null) map[label] = failure;
  }
  return map;
}
