import 'package:duelink/duelink.dart';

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
    this.selectedOptionIndices = const {},
    this.announceCardDeclarableCodes,
    this.tossEvent,
    this.tossTick = 0,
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
  final Set<int> selectedOptionIndices;

  /// 宣言卡名的可宣言卡码集合；null 表示自由宣言（任意卡名）。
  final Set<int>? announceCardDeclarableCodes;

  /// 最近一次抛硬币/掷骰子的结果；只用于展示，不是选择题面。
  final TossEvent? tossEvent;

  /// 结果序号：每次收到 MSG_TOSS_* 自增，UI 据此触发一次性揭示动画。
  final int tossTick;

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
    Set<int>? selectedOptionIndices,
    Object? announceCardDeclarableCodes = _undefined,
    Object? tossEvent = _undefined,
    int? tossTick,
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
      selectedOptionIndices:
          selectedOptionIndices ?? this.selectedOptionIndices,
      announceCardDeclarableCodes:
          identical(announceCardDeclarableCodes, _undefined)
          ? this.announceCardDeclarableCodes
          : announceCardDeclarableCodes as Set<int>?,
      tossEvent: identical(tossEvent, _undefined)
          ? this.tossEvent
          : tossEvent as TossEvent?,
      tossTick: tossTick ?? this.tossTick,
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

  int get inlineSelectedCount => selectedOptionIndices.length;

  /// 当前勾选是否满足「可确认」条件。
  ///
  /// 判定下沉到题面变体自身（[SelectPrompt.canConfirmSelection]）：默认按
  /// 数量下限，SUM 变体覆盖为引擎合计校验；这里只做空状态兜底。
  bool get inlineSelectCanConfirm =>
      currentSelect?.canConfirmSelection(selectedOptionIndices) ?? false;

  /// 当前为放置选择（MSG_SELECT_PLACE）时的可放置槽位 key 集合，
  /// 供场地组件直接高亮对应槽位。
  ///
  /// 槽位推导下沉到 [PlacePrompt.placeTargetKeys]（其余变体为空集）。
  Set<String> get placeTargetFieldKeys =>
      currentSelect?.placeTargetKeys ?? const {};

  /// 就地选择的提示文案。无当前题面时返回空串
  /// （selector 会在 clearSelect 后的空状态下重新求值，不能在这里崩）。
  ///
  /// 「服务端文案优先 + 多选追加进度」的统一模板与各变体的兜底文案
  /// 下沉到 [SelectPrompt.hintText] / [SelectPrompt.defaultHintText]。
  String get selectHint =>
      currentSelect?.hintText(
        selectedCount: selectedOptionIndices.length,
        serverHint: hint,
      ) ??
      '';
}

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

  String get label => switch (type.index) {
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

/// 抛硬币 / 掷骰子的结果展示模型（只展示，不是选择题面）。
/// 随机结果的种类。
enum TossKind {
  /// MSG_TOSS_COIN：每项 0=反面，1=正面。
  coin,

  /// MSG_TOSS_DICE：每项为骰面（1~6）。
  dice,
}

/// 一次抛硬币/掷骰子的结果，供 [SelectState.tossEvent] 承载。
class TossEvent {
  const TossEvent({
    required this.kind,
    required this.player,
    required this.results,
  });

  final TossKind kind;

  /// 发起者（0/1）；UI 用它区分「我方/对方」。
  final int player;

  /// 每一次的结果：硬币 0/1，骰子 1~6。
  final List<int> results;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
          other is TossEvent &&
              other.kind == kind &&
              other.player == player &&
              other.results.length == results.length &&
              _sameResults(other.results, results);

  static bool _sameResults(List<int> a, List<int> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(kind, player, Object.hashAll(results));

  @override
  String toString() => 'TossEvent(kind:$kind player:$player results:$results)';
}


