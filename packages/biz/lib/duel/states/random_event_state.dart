import 'package:duelink/duelink.dart' show CardLocation, HandType;

/// 随机判定事件（抛硬币 / 掷骰子 / 猜拳 / 随机选中）。
///
/// 用 sealed 联合体而不是「判别枚举 + 载荷字段」：
/// 1. 各类事件载荷不同（硬币 0/1、骰子 1~6、猜拳只带玩家、结果带双方出拳、
///    随机选中带卡位置列表），并到同一个类里必然出现一堆可空字段；
/// 2. 判别由**类型**承担，消费方 `switch` 穷举，新增事件时漏处理会编译报错；
///    旧的 `TossKind { coin, dice }` 与「类型 + 判别值」双源同义，已删除。
sealed class RandomEvent {
  const RandomEvent();

  /// 发起者（0/1）；只有「结果揭示」这类无归属事件返回 null。
  int? get player;
}

/// 抛硬币（MSG_TOSS_COIN）：每项 0=反面，1=正面。
final class CoinToss extends RandomEvent {
  const CoinToss({required this.player, required this.results});

  /// 发起者（0/1）；UI 用它区分「我方 / 对方」。
  @override
  final int player;

  final List<int> results;

  /// 第 [index] 枚硬币是否正面（越界视为反面）。
  bool isHeads(int index) =>
      index >= 0 && index < results.length && results[index] == 1;
}

/// 掷骰子（MSG_TOSS_DICE）：每项为骰面 1~6。
final class DiceRoll extends RandomEvent {
  const DiceRoll({required this.player, required this.results});

  @override
  final int player;

  final List<int> results;

  /// 骰面合计（UI 展示「掷出 7 点」用）。
  int get total => results.fold(0, (sum, face) => sum + face);
}

/// 随机选中（MSG_RANDOM_SELECTED）：引擎随机挑出的卡。
///
/// 与抛硬币/骰子同类：一次性、只展示、不需要回包。载荷是**位置**而不是
/// 卡码——引擎只告诉我们选中了哪些位置，卡码要靠前后的 MOVE/UPDATE 推断，
/// 因此这里原样保留位置，由消费方结合当时的场地状态决定怎么展示。
final class RandomSelected extends RandomEvent {
  const RandomSelected({required this.player, required this.cards});

  @override
  final int player;

  /// 被选中的卡位置（手牌/场上/卡组，按引擎下发的顺序）。
  final List<CardLocation> cards;

  int get count => cards.length;
}

/// 局内猜拳**出题**（MSG_ROCK_PAPER_SCISSORS）：等本机出拳，必须回包。
final class RpsChallenge extends RandomEvent {
  const RpsChallenge(this.player);

  /// 请求方（恒为本机；对手请求在消息路由里就被丢弃）。
  @override
  final int player;
}

/// 局内猜拳**结果**：双方出拳揭晓。
///
/// 出拳用协议的整数编码（1=剪刀 2=石头 3=布），与 [MsgHandRes] 一致；
/// 不用 HandType 是因为结果消息本身就是裸 int，转来转去只会多一层映射。
final class RpsReveal extends RandomEvent {
  const RpsReveal({required this.mine, required this.theirs});

  final int mine;
  final int theirs;

  /// 结果揭示没有发起者（双方都在场）。
  @override
  int? get player => null;

  RpsOutcome get outcome {
    if (mine == theirs) return RpsOutcome.draw;
    final wins =
        (mine == 1 && theirs == 3) ||
        (mine == 2 && theirs == 1) ||
        (mine == 3 && theirs == 2);
    return wins ? RpsOutcome.win : RpsOutcome.lose;
  }
}

/// 猜拳出拳的整数编码 → 中文（与 [MsgHandRes] 一致：1=剪刀 2=石头 3=布）。
///
/// 放在状态层而不是各 UI/路由各写一份：回包、战报、揭示层用的是同一套
/// 编码，三处各写一遍必然漂移（曾经 router 与 overlay 各有一份）。
String handLabelOf(int hand) => switch (hand) {
  1 => '剪刀',
  2 => '石头',
  3 => '布',
  _ => '无',
};

enum RpsOutcome { win, lose, draw }

/// 随机判定事件的展示状态。
///
/// 只承载「一次性揭示动画」所需的数据：纯展示，不阻塞对局、不需要回包。
/// 猜拳**出题**的回包入口仍在 `SelectNotifier`（它持有 duelService 与
/// MSG_RETRY 重开缓存），本状态只负责显示。
class RandomEventState {
  const RandomEventState({this.event, this.tick = 0});

  /// 最近一次随机事件；null = 没有待展示的事件。
  final RandomEvent? event;

  /// 事件序号：每次展示自增，UI 据此重播一次性动画。
  final int tick;

  RandomEventState copyWith({RandomEvent? event, int? tick}) {
    return RandomEventState(
      event: event ?? this.event,
      tick: tick ?? this.tick,
    );
  }
}
