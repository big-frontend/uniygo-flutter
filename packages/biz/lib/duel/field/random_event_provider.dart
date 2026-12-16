import 'package:duelink/duelink.dart'
    show
        CardLocation,
        CtosGameMsgResponse,
        HandType,
        IDuelService,
        MsgRandomSelected,
        MsgStart,
        MsgToss;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../service_providers.dart';
import '../states/random_event_state.dart';

part 'random_event_provider.g.dart';

// 随机判定事件层：抛硬币 / 掷骰子 / 猜拳出题 / 猜拳结果 / 随机选中。
//
// 共同点：都是一次性的「随机判定」，只驱动一段揭示动画，不需要回包门禁
// （猜拳出拳的回包入口在 RandomEventNotifier 自己身上）。引擎把它们归在
// 同一族消息里，客户端也就归在同一层——否则每加一种随机消息，路由里就多
// 一段 ad-hoc 的 log + toast。
//
// 为什么从 SelectState 拆出来：原先 tossEvent/tossTick/rpsPlayer 三个字段
// 让 SelectState 的 copyWith 多背 3 个参数，而它们的生命周期与题面无关
// （掷骰子可以在没有任何题面时发生）。

/// 随机判定事件的 Notifier。
///
/// keepAlive: true 与其它房间级 provider 一致；按房间 ProviderScope
/// override 隔离。
@Riverpod(keepAlive: true)
class RandomEventNotifier extends _$RandomEventNotifier {
  IDuelService? _duelService;

  /// 我方引擎玩家编号：MSG_START 时按 isPlayer0 登记。
  ///
  /// 本层需要「谁是我」判断哪些随机判定该弹给本机（本地 AI 房会把
  /// 对手的猜拳题面也发下来），放在成员里就不必让调用方每次都从 board
  /// 现取、也不用在编排层堆 if。
  int myController = 0;

  /// MSG_START：登记座位。
  void applyStart(MsgStart msg) {
    // 战报**不**清：复盘与结算页要看得到本局全部记录，跨局由
    // [maxDuelLogs] 上限兜底（房间内累积）。
    // 随机判定层是一次性揭示，跨局残留会飘进新一局，这里收掉。
    dismiss();
    myController = msg.isPlayer0 ? 0 : 1;
  }

  @override
  RandomEventState build() {
    _duelService = ref.watch(duelServiceProvider);
    return const RandomEventState();
  }

  /// 抛硬币（MSG_TOSS_COIN）。
  void showCoin(MsgToss msg) => _show(
    CoinToss(player: msg.player, results: List<int>.unmodifiable(msg.results)),
  );

  /// 掷骰子（MSG_TOSS_DICE）。
  void showDice(MsgToss msg) => _show(
    DiceRoll(player: msg.player, results: List<int>.unmodifiable(msg.results)),
  );

  /// 随机选中（MSG_RANDOM_SELECTED）。
  void showRandomSelected(MsgRandomSelected msg) => _show(
    RandomSelected(
      player: msg.player,
      cards: List<CardLocation>.unmodifiable(msg.cards),
    ),
  );

  /// 局内猜拳出题（MSG_ROCK_PAPER_SCISSORS）。
  /// 局内猜拳出题。
  ///
  /// 归属判断收在本层：本地 AI 房会把对手的题面也发下来，非本机的
  /// 猜拳不该弹窗（防闪窗），弹了等于替对手作答。
  void showRpsChallenge(int player) {
    if (player != myController) return;
    _show(RpsChallenge(player));
  }

  /// 局内猜拳结果（双方出拳揭晓）。
  void showRpsReveal({required int mine, required int theirs}) =>
      _show(RpsReveal(mine: mine, theirs: theirs));

  /// 收掉当前事件（动画播完 / 回包后调用）。
  void dismiss() {
    if (state.event == null) return;
    state = RandomEventState(event: null, tick: state.tick);
  }

  void _show(RandomEvent event) {
    // 猜拳出题是必答且独占一个弹窗：别的随机事件不能把它顶掉，
    // 否则弹窗消失、服务端还在等回包，对局会卡到超时。揭示类事件
    // （猜拳结果）允许顶替——那正是同一题面的收尾。
    if (state.event is RpsChallenge && event is! RpsReveal) return;
    state = RandomEventState(event: event, tick: state.tick + 1);
  }

  /// 局内猜拳出拳：回一字节 CTOS_RESPONSE。
  ///
  /// 出拳即收掉题面；本层不参与 MSG_RETRY 重开（那是选择题面的事）。
  void respondRockPaperScissors(HandType hand) {
    final event = state.event;
    if (event is! RpsChallenge || hand == HandType.unknown) return;
    _duelService?.playGameResponse(CtosGameMsgResponse.selectRps(hand));
    // 出拳即收掉题面：猜拳是必答且单个的（没有「同时两手」的语义）。
    dismiss();
  }
}
