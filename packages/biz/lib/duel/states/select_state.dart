import 'package:duelink/duelink.dart';

import 'field_zone_key.dart';
import 'playmat_resolved_action.dart';
import 'select/select_prompt.dart';

/// copyWith 里「未传参 = 保持原值」的哨兵（用于区分显式传 null）。
const Object _undefined = Object();

/// 服务端下发的选择题类型，与 ocgcore 的 MSG_SELECT_* 消息一一对应，
/// 决定 [SelectPrompt] 的呈现方式与响应编码。
/// 选择提示的统一呈现方式：由业务侧（store）判定，
/// 页面只消费该结果插入对应 UI，不再各自判断互斥关系。
enum SelectPromptMode {
  /// 无选择题面，或阶段指令题面（由阶段菜单处理）。
  none,

  /// 放置选择：可放置槽位已在场地组件上高亮，仅显示提示横幅。
  place,

  /// 就地选择：高亮手牌/场上卡 + 底部操作栏。
  inline,

  /// 模态弹窗（CardSelector / PositionSelector 等阻断式 UI）。
  modal,
}

/// 作答槽位状态：服务端下发、等待玩家作答、必须回包的选择题，不可变快照。
///
/// 「必须回包」是与确认展示（CardConfirmState，只展示不回包）的
/// 本质区别：这里每个题面都阻塞对局，直到玩家作答或取消。
///
/// 字段全部只读，变更通过 [copyWith] 生成新快照；
/// MSG_SELECT_* 消息应用与 respond* 编码逻辑收敛在 [SelectNotifier]。
class SelectState {
  const SelectState({
    this.selectedIdleActions = const [],
    this.selectedBattleActions = const [],
    this.enableBp = false,
    this.enableM2 = false,
    this.enableEp = false,
    this.currentSelect,
    this.hint,
    this.generation = 0,
    this.cancelable = false,
    this.rpsPlayer,
    this.inlineSelectedOptionIndices = const {},
    this.announceCardDeclarableCodes,
  });

  final List<IdleAction> selectedIdleActions;
  final List<BattleAction> selectedBattleActions;
  final bool enableBp;
  final bool enableM2;
  final bool enableEp;

  /// 当前作答槽位的题面（这道题本身）；null 表示没有待作答的题面。
  final SelectPrompt? currentSelect;

  /// 当前作答槽位的引擎提示文案（MSG_HINT selectMessage 解析结果，
  /// 如「请选择攻击对象」）。为空时由 UI 按题型回退到默认文案。
  final String? hint;

  /// 作答槽位序号：每进入一次作答自增（只增不减）。
  ///
  /// UI 渲染时记下该值，回包时原样带回；服务端题面已更换后到达的
  /// 陈旧响应会被 [SelectNotifier] 丢弃。
  final int generation;

  /// 当前作答槽位是否可取消（引擎 cancelable 语义）。
  final bool cancelable;

  /// 局内猜拳请求的玩家编号；非 null 表示正在等本机出剪刀/石头/布。
  ///
  /// 这是 MSG_ROCK_PAPER_SCISSORS 的必答题面，和 [currentSelect] 互斥：
  /// 出拳后清空。对手的猜拳请求（本地 AI 房）不会写进这个字段。
  final int? rpsPlayer;

  /// 就地选择（高亮手牌/场上卡代替 CardSelector 弹窗）时已勾选的选项下标。
  final Set<int> inlineSelectedOptionIndices;

  /// 宣言卡名的可宣言卡码集合；null 表示自由宣言（任意卡名）。
  final Set<int>? announceCardDeclarableCodes;

  SelectState copyWith({
    List<IdleAction>? selectedIdleActions,
    List<BattleAction>? selectedBattleActions,
    bool? enableBp,
    bool? enableM2,
    bool? enableEp,
    Object? currentSelect = _undefined,
    Object? hint = _undefined,
    int? generation,
    bool? cancelable,
    Object? rpsPlayer = _undefined,
    Set<int>? inlineSelectedOptionIndices,
    Object? announceCardDeclarableCodes = _undefined,
  }) {
    return SelectState(
      selectedIdleActions: selectedIdleActions ?? this.selectedIdleActions,
      selectedBattleActions:
          selectedBattleActions ?? this.selectedBattleActions,
      enableBp: enableBp ?? this.enableBp,
      enableM2: enableM2 ?? this.enableM2,
      enableEp: enableEp ?? this.enableEp,
      currentSelect: identical(currentSelect, _undefined)
          ? this.currentSelect
          : currentSelect as SelectPrompt?,
      hint: identical(hint, _undefined) ? this.hint : hint as String?,
      generation: generation ?? this.generation,
      cancelable: cancelable ?? this.cancelable,
      rpsPlayer: identical(rpsPlayer, _undefined)
          ? this.rpsPlayer
          : rpsPlayer as int?,
      inlineSelectedOptionIndices:
          inlineSelectedOptionIndices ?? this.inlineSelectedOptionIndices,
      announceCardDeclarableCodes:
          identical(announceCardDeclarableCodes, _undefined)
          ? this.announceCardDeclarableCodes
          : announceCardDeclarableCodes as Set<int>?,
    );
  }

  // ──────────────────────────────────────────
  // 纯派生读取（不依赖战场状态）
  // ──────────────────────────────────────────

  bool get isWaitingForInput => currentSelect != null || rpsPlayer != null;

  /// 是否有待作答的局内猜拳。
  bool get hasRpsPrompt => rpsPlayer != null;
  bool get hasIdleCommand => currentSelect is IdleCmdPrompt;
  bool get hasBattleCommand => currentSelect is BattleCmdPrompt;
  bool get hasPhaseCommand => hasIdleCommand || hasBattleCommand;

  /// 是否有待作答的题面。
  ///
  /// 题面归属不再随题面存字段：非本机玩家的题面在 apply* 阶段就被丢弃，
  /// 因此「有题面」等价于「本机玩家的题面」。
  bool get hasActivePrompt => currentSelect != null;
  bool get canOpenPhaseMenu => hasActivePrompt && hasPhaseCommand;

  int get inlineSelectedCount => inlineSelectedOptionIndices.length;

  bool get inlineSelectCanConfirm {
    final select = currentSelect;
    if (select == null) return false;
    if (select is SumPrompt) {
      // SumPrompt 的可确认性由引擎校验决定（数量/合计两重约束），
      // 不是简单的 count >= min。
      return sumSelectionIsValid(
        mustOptions: select.mustOptions,
        options: select.options,
        sumTarget: select.sumTarget,
        sumExact: select.sumExact,
        min: select.min,
        max: select.max,
        selectedIndices: inlineSelectedOptionIndices,
      );
    }
    // 非 SUM：勾选数达到张数下限即可确认（无数量字段的变体为 1）。
    final min = switch (select) {
      CardPrompt(:final min) ||
      ChainPrompt(:final min) ||
      PlacePrompt(:final min) ||
      TributePrompt(:final min) ||
      UnselectPrompt(:final min) ||
      SortPrompt(:final min) => min,
      _ => 1,
    };
    return inlineSelectedOptionIndices.length >= min;
  }

  /// 当前为放置选择（MSG_SELECT_PLACE）时的可放置槽位 key 集合，
  /// 供场地组件直接高亮对应槽位。
  Set<String> get placeTargetFieldKeys {
    final select = currentSelect;
    if (select is! PlacePrompt) return const {};
    return {
      for (final option in select.options)
        if (option.zone == CARD_ZONE_MZONE || option.zone == CARD_ZONE_SZONE)
          zoneKeyOf(option.controller, option.zone, option.sequence),
    };
  }

  /// 就地选择的提示文案。无当前题面时返回空串
  /// （selector 会在 clearSelect 后的空状态下重新求值，不能在这里崩）。
  String get inlineSelectHint {
    final select = currentSelect;
    if (select == null) return '';
    final count = inlineSelectedOptionIndices.length;
    // 引擎下发的选择提示优先（如「请选择攻击对象」）；多选时附推进度。
    final hintText = hint;
    if (hintText != null && hintText.isNotEmpty) {
      // 张数上限：只有携带数量约束的变体有该字段（其余为 1）。
      final max = switch (select) {
        CardPrompt(:final max) ||
        PlacePrompt(:final max) ||
        TributePrompt(:final max) ||
        UnselectPrompt(:final max) ||
        SumPrompt(:final max) ||
        SortPrompt(:final max) => max,
        _ => 1,
      };
      return max > 1 ? '$hintText ($count/$max)' : hintText;
    }
    // 直接对题面变体做模式匹配：文案所需的字段由各变体自己持有。
    switch (select) {
      case ChainPrompt():
        return '选择要发动连锁的卡';
      case PlacePrompt(:final options):
        // 放置选择（MSG_SELECT_PLACE/DISFIELD）：可选槽位已高亮在场地。
        // 注意：duel_room1/2 的 SelectPromptLayer 对 place 模式自带文案，
        // 此分支主要服务 duel_room3 的通用横幅（DuelSelectOverlay 对所有
        // 题面类型都展示 inlineSelectHint）。
        return options.length <= 1
            ? '请选择放置区域'
            : '请选择放置区域（可选 ${options.length} 处）';
      case TributePrompt(:final max):
        return max == 1 ? '请选择解放的怪兽' : '选择解放的怪兽 ($count/$max)';
      case UnselectPrompt():
        return '已选择 $count 张卡，点卡切换，满足条件后完成';
      case SumPrompt(:final sumExact, :final sumTarget, :final max):
        return sumExact
            ? '选择卡使合计等于 $sumTarget'
            : '按等级合计选择卡 ($count/$max)';
      case CounterPrompt(:final counterRequired):
        return '选择要移除的指示物（共 $counterRequired 个）';
      case CardPrompt(:final min, :final max):
      case SortPrompt(:final min, :final max):
        return max == 1
            ? '请选择 1 张卡'
            : '选择 $min-$max 张卡 ($count/$max)';
      default:
        // 其余变体没有数量字段（min==max==1）。
        return '请选择 1 张卡';
    }
  }
}

// ──────────────────────────────────────────
// 题面变体语义：是否可就地作答
// ──────────────────────────────────────────

/// 该题面变体是否支持就地选择（高亮手牌/场上卡代替 CardSelector 弹窗）。
///
/// 只判「变体是否参与就地交互」，选项是否落在可点击位置另由战场事实判定
/// （field/action_resolve.dart 的 resolveInlineSelectActive）。
/// 排序/计数器/效果选项等交互复杂或没有场上位置的题面仍走弹窗。
bool isInlineSelectPrompt(SelectPrompt select) => switch (select) {
  ChainPrompt() ||
  CardPrompt() ||
  TributePrompt() ||
  UnselectPrompt() ||
  SumPrompt() => true,
  _ => false,
};

// ──────────────────────────────────────────
// 阶段指令题面的可执行动作
//
// 这两类是 SelectState.selectedIdleActions / selectedBattleActions 的元素类型，
// 语义上属于 SelectState，故与状态同文件（而不在 select_prompt.dart）。
// IdleCmdPrompt / BattleCmdPrompt 本身没有专有字段承载它们。
// ──────────────────────────────────────────

/// 主阶段可执行动作（MSG_SELECT_IDLECMD 的一项）：
/// 召唤/特召/改表示/盖放/发动，[type] 为引擎指令序号。
class IdleAction {
  final IdleCmdType type;
  final int sequence;
  final int code;
  final int controller;
  final int location;
  final int locationSequence;
  final int position;

  const IdleAction({
    required this.type,
    required this.sequence,
    required this.code,
    required this.controller,
    required this.location,
    this.locationSequence = 0,
    required this.position,
  });

  String label(int myController) => switch (type.index) {
    0 => '召唤',
    1 => controller == myController ? '特殊召唤（己方）' : '特殊召唤（对方）',
    2 => '改变表示形式',
    3 || 4 => '盖放',
    5 => '发动效果',
    _ => '行动 #$sequence',
  };

  PlaymatResolvedActionKind get kind => switch (type.index) {
    0 => PlaymatResolvedActionKind.summon,
    1 => PlaymatResolvedActionKind.specialSummon,
    2 => PlaymatResolvedActionKind.positionChange,
    3 => PlaymatResolvedActionKind.monsterSet,
    4 => PlaymatResolvedActionKind.spellSet,
    5 => PlaymatResolvedActionKind.activate,
    _ => PlaymatResolvedActionKind.unknown,
  };
}

/// 战斗阶段可执行动作（MSG_SELECT_BATTLE_CMD 的一项）：
/// 发动效果或（直接）攻击，[type] 为引擎指令序号。
class BattleAction {
  final BattleCmdType type;
  final int sequence;
  final int code;
  final int attackerController;
  final int attackerLocation;
  final int attackerSequence;
  final int attackerPosition;
  final bool directAttack;
  final int targetController;
  final int targetLocation;
  final int targetSequence;
  final int targetPosition;

  const BattleAction({
    required this.type,
    required this.sequence,
    this.code = 0,
    required this.attackerController,
    required this.attackerLocation,
    required this.attackerSequence,
    required this.attackerPosition,
    required this.directAttack,
    this.targetController = 0,
    this.targetLocation = 0,
    this.targetSequence = 0,
    this.targetPosition = 0,
  });

  String get label => switch (type) {
    0 => '发动效果',
    1 => directAttack ? '直接攻击' : '攻击',
    _ => '行动 #$sequence',
  };

  PlaymatResolvedActionKind get kind => switch (type.index) {
    0 => PlaymatResolvedActionKind.activate,
    1 =>
      directAttack
          ? PlaymatResolvedActionKind.directAttack
          : PlaymatResolvedActionKind.attack,
    _ => PlaymatResolvedActionKind.unknown,
  };
}

