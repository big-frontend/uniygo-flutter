import 'dart:math' as math;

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
}

/// 选择题面中的一个可选项（卡 + 位置；SUM/COUNTER 语义见字段注释）。
class SelectOption {
  final int code;
  final int controller;
  final int zone;
  final int sequence;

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
bool isForcedSingleSelect(
  SelectPrompt prompt, {
  required bool cancelable,
}) {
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
