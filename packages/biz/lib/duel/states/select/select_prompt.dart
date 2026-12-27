import 'dart:math' as math;

import 'package:duelink/duelink.dart' show CARD_ZONE_MZONE, CARD_ZONE_SZONE;

import '../../../util/field_zone_key.dart';

part 'idle_cmd_prompt.dart';
part 'battle_cmd_prompt.dart';
part 'card_prompt.dart';
part 'chain_prompt.dart';
part 'option_prompt.dart';
part 'announce_card_prompt.dart';
part 'announce_number_prompt.dart';
part 'announce_attrib_prompt.dart';
part 'announce_race_prompt.dart';
part 'position_prompt.dart';
part 'effect_yn_prompt.dart';
part 'yes_no_prompt.dart';
part 'place_prompt.dart';
part 'tribute_prompt.dart';
part 'unselect_prompt.dart';
part 'sum_prompt.dart';
part 'counter_prompt.dart';
part 'sort_prompt.dart';

/// 选择题面的公共基类（纯判别类）。
///
/// 每个 MSG_SELECT_* / MSG_ANNOUNCE_* 类型对应一个 final 变体，
/// 变体只持有「这道题的内容」（候选项、张数约束、合计目标等）。
///
/// 描述「当前这个作答槽位」的三项元数据（hint / generation / cancelable）
/// 已上移到 [SelectState]：同一时刻只有一个题面，槽位元数据与题面分属
/// 两个层次，放在状态上可让 18 个变体不再重复转发/拷贝/比较它们。
///
/// 题型判定一律经模式匹配（不再有 SelectType 判别值 / type getter）。
sealed class SelectPrompt {
  const SelectPrompt();

  /// 这类题面是否支持「点手牌/场上卡」就地选择（高亮可点的卡代替 CardSelector
  /// 弹窗）。选项是否真的落在可点击位置另由战场事实判定
  /// （见 util/action_resolve.dart 的 resolveInlineSelectActive）。
  ///
  /// 抽象成员：新增变体必须显式声明，不能靠基类默认 false 静默降级。
  bool get supportsInlineSelect;

  /// 可选数量下限；null 表示该题型没有数量约束（不适用）。
  ///
  /// 只有带数量字段的变体用 final int min; 隐式覆盖（协变返回），
  /// 其余变体继承 null，不再带一个假的哨兵值。
  int? get min => null;

  /// 可选数量上限；null 表示该题型没有数量约束（不适用）。
  int? get max => null;

  /// 当前勾选是否满足「可确认」条件。默认按数量下限判定；
  /// 合计类题面（SUM）覆盖为引擎校验。
  bool canConfirmSelection(Set<int> selectedIndices) =>
      selectedIndices.length >= (min ?? 1);

  /// 就地选择操作栏的提示文案。
  ///
  /// 统一模板放在基类：引擎下发的 MSG_HINT 文案优先（多选时追加进度），
  /// 没有服务端文案时回退到变体自己的 [defaultHintText]。
  String hintText({required int selectedCount, String? serverHint}) {
    final limit = max;
    if (serverHint != null && serverHint.isNotEmpty) {
      return limit != null && limit > 1
          ? '$serverHint ($selectedCount/$limit)'
          : serverHint;
    }
    return defaultHintText(selectedCount);
  }

  /// 变体自己的兜底提示文案（服务端没给 MSG_HINT 时使用）。
  String defaultHintText(int selectedCount);

  /// 就地选择是否需要「确认」按钮（多选提交；单选点卡即提交）。
  ///
  /// 判定只看数量约束：下限或上限不为 1 就需要用户显式确认。
  bool get needsConfirmAction => (min ?? 1) != 1 || (max ?? 1) != 1;

  /// 就地选择是否需要「完成」按钮（解除选择的收尾动作）。
  ///
  /// 默认没有；[UnselectPrompt] 覆盖为服务端下发的 finishable。
  bool get needsFinishAction => false;

  /// 取消按钮文案；返回 null 表示当前题面不可取消。
  ///
  /// [cancelable] 来自服务端（作答槽位元数据），文案随题面语义变化：
  /// 连锁窗口是「不连锁」，其余是「取消」。
  String? cancelLabel({required bool cancelable}) => cancelable ? '取消' : null;

  /// 这道题的候选项；不携带候选项的变体为空表。
  ///
  /// 自带 options 字段的变体由字段隐式实现，其余继承空表——
  /// 因此调用方一律用 [optionsOf] 或本 getter，不再对变体做 switch。
  List<SelectOption> get options => const [];

  /// 放置选择的可放置槽位 key 集合（`controller_zone_sequence`）；
  /// 只有 [PlacePrompt] 非空，其余变体默认空集。
  Set<String> get placeTargetKeys => const {};
}

/// 选择题面中的一个可选项（卡 + 位置；SUM/COUNTER 语义见字段注释）。
class SelectOption {
  final int code;
  final int controller;
  final int zone;
  final int sequence;
  final int? overlaySequence;

  /// SUM 选项：合计参数 1（引擎 sum_param 的 o1）。
  /// COUNTER 选项：该卡当前可用的指示物数。
  final int? level;

  /// SUM 选项：合计参数 2（引擎 sum_param 的 o2）。
  /// null 或 0 表示与 [level] 相同（引擎 o2==0 时只有 o1 生效）。
  final int? level2;
  final int? position;
  final String? label;

  const SelectOption({
    required this.code,
    this.controller = 0,
    this.zone = 0,
    this.sequence = 0,
    this.overlaySequence,
    this.level,
    this.level2,
    this.position,
    this.label,
  });
}

/// 判断题面是否为「恰好一个必选项且不可取消」的无脑单选，命中时可
/// 直接代为应答、无需弹窗（见 SelectNotifier._tryAutoAnswer）。
///
/// 条件：card / tribute 两类「选卡」题面（发动效果后「只有一个必选对象/
/// 解放」最常见，且应答格式统一为 selectMulti 下标）、唯一选项、必选
/// （min>=1）、不可取消。其余题面（yes/no、position、option、chain 等）
/// 涉及真实取舍，不自动代答。
///
/// [cancelable] 由调用方从作答槽位状态（SelectState.cancelable）传入。
///
/// 题面归属由入口保证：非本机玩家的题面在 apply* 阶段就丢弃，
/// 能落到 state.currentSelect 的题面一定是本机玩家的，故此处不再校验玩家。
bool isForcedSingleSelect(SelectPrompt prompt, {required bool cancelable}) {
  // 只有 card / tribute 两类「选卡」题面会代为应答：其余变体没有候选段
  // （或涉及真实取舍），一律不自动代答。
  final (options, min) = switch (prompt) {
    CardPrompt(:final options, :final min) => (options, min),
    TributePrompt(:final options, :final min) => (options, min),
    _ => (const <SelectOption>[], 0),
  };
  if (options.length != 1) return false;
  if (min < 1) return false;
  if (cancelable) return false;
  return true;
}
