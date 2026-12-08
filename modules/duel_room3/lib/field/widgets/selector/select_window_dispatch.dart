
import '../../models/select_modal.dart';
import 'package:biz/duel/states/select/select_prompt.dart';



// ─────────────────────── 选择窗口分发（原本在 util/select_dispatch.dart）───
//
// 这三个纯函数决定「弹哪种窗 / 就地栏显示哪个动作 / 取消按钮叫什么」。
// 独立成文件，DuelSelectOverlay 与测试都从这里取。

/// 按窗口变体决定 modal 弹窗种类。
///
/// card/tribute/chain/unselect/sum 在选项落在非可见区域（墓地/卡组/除外/
/// 对方手牌等）时无法就地点击，必须回退到卡网格弹窗——否则玩家没有任何
/// 可选入口，对局死锁（死苏取墓地对象是极常见场景）。
///
/// 阶段指令（idle/battle）与放置窗口没有 modal 形态，统一归 none。
SelectModalKind selectModalKind(SelectPrompt select) => switch (select) {
  YesNoPrompt() || EffectYnPrompt() => SelectModalKind.yesNo,
  OptionPrompt() ||
  AnnounceNumberPrompt() ||
  AnnounceAttribPrompt() ||
  AnnounceRacePrompt() => SelectModalKind.option,
  PositionPrompt() => SelectModalKind.position,
  AnnounceCardPrompt() => SelectModalKind.announceCard,
  CardPrompt() ||
  TributePrompt() ||
  ChainPrompt() ||
  UnselectPrompt() ||
  SumPrompt() => SelectModalKind.cardGrid,
  CounterPrompt() => SelectModalKind.counter,
  SortPrompt() => SelectModalKind.sort,
  _ => SelectModalKind.none,
};

/// 就地选择需要哪个动作按钮：
/// - unselect 是「完成」语义（回 -1 确认当前勾选），绝不能走
///   respondInlineMulti（它只特判 tribute/sum，unselect 会发错包）；
/// - chain 点卡即答，无确认；
/// - tribute/sum 恒需确认；card 仅多选（max>1）需确认。
InlineSelectAction inlineSelectAction(SelectPrompt select) {
  // 直接对窗口变体做模式匹配：finishable / max 只由对应变体持有。
  switch (select) {
    case UnselectPrompt(:final finishable):
      return finishable ? InlineSelectAction.finish : InlineSelectAction.none;
    case ChainPrompt():
      return InlineSelectAction.none;
    case TributePrompt():
    case SumPrompt():
      return InlineSelectAction.confirm;
    case CardPrompt(:final max):
      return max > 1 ? InlineSelectAction.confirm : InlineSelectAction.none;
    default:
      return InlineSelectAction.none;
  }
}

/// 就地选择栏的取消按钮文案；不可取消的题面返回 null（不显示按钮）。
/// chain 题面的取消语义是「不连锁」。
///
/// [cancelable] 由调用方从作答槽位（SelectState.cancelable）传入；
/// 题面本身只描述「这道题的内容」，不再持有可取消性。
String? inlineCancelLabel(SelectPrompt select, bool cancelable) =>
    cancelable ? (select is ChainPrompt ? '不连锁' : '取消') : null;
