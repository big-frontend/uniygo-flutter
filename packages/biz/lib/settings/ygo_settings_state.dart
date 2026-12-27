import '../duel/states/chain_response_mode.dart';
import 'ai_settings.dart';
import 'duel_room_renderer.dart';
import 'duel_server.dart';

/// 决斗相关的全局设置项（跨对局持久化）。
///
/// 定义与 SharedPreferences 持久化都在 biz（共享层），使「设置 UI」
/// 与「对局包」能消费而不产生包间依赖：
/// - 各模块只依赖 biz 里的 provider，不依赖设置包；
/// - 设置页面由宿主在路由表注册到 Routes.settings，其他模块通过
///   `context.push(Routes.settings)` 打开。
class YgoSettingsState {
  const YgoSettingsState({
    this.chainResponseMode = ChainResponseMode.always,
    this.chainMultiSelect = false,
    this.autoMonsterPosition = false,
    this.autoSpellTrapPosition = false,
    this.spectateJumpToCurrent = false,
    this.replaySpeedFactor = 1.0,
    this.autoHand = false,
    this.autoTurnOrder = false,
    this.soundEnabled = true,
    this.recordDuels = true,
    this.symmetricDuelLayout = false,
    this.aiServer233 = true,
    this.aiModel = AiModel.onDevice,
    this.duelRoomRenderer = DuelRoomRenderer.room2d,
    this.duelServer = DuelServerPreference.mercury233,
  });

  /// 可选连锁（MSG_SELECT_CHAIN）的响应模式：每次询问 / 智能响应 / 不响应。
  /// 设置弹窗与对局工具栏共用这一份全局设置。
  final ChainResponseMode chainResponseMode;

  /// 可选连锁是否允许按顺序多选多个连锁，默认关闭（每次只选一个连锁）。
  final bool chainMultiSelect;

  /// 自动选择怪兽卡放置位置（MSG_SELECT_PLACE 时自动回包）。
  final bool autoMonsterPosition;

  /// 自动选择魔陷卡放置位置（MSG_SELECT_PLACE 时自动回包）。
  final bool autoSpellTrapPosition;

  /// 观战中途进入时直接跳到当前局面（false = 带节奏地快速回放历史消息）。
  /// 仅观战局生效（MSG_START 的 isObserver 判定），玩家对局不受影响。
  final bool spectateJumpToCurrent;

  /// 对局消息回放速度倍率：节奏泵各档间隔 ÷ 倍率（2.0 = 快一倍）。
  /// 「跳到当前局面」模式下无效。
  final double replaySpeedFactor;

  /// 等候厅：自动猜拳（开启后快速随机出拳）。
  final bool autoHand;

  /// 等候厅：自动选择先后手（开启后立即随机选择）。
  final bool autoTurnOrder;

  /// 音效总开关。
  final bool soundEnabled;

  /// 自动保存自己参与的比赛录像；观众身份始终不录制。
  final bool recordDuels;
  final bool symmetricDuelLayout;

  /// AI 来源：是否使用 233 服 AI（false = 本地 AI）。
  final bool aiServer233;

  /// 本地 AI 推理模型。
  final AiModel aiModel;

  /// 决斗房渲染实现（2D / 3D）。
  final DuelRoomRenderer duelRoomRenderer;

  final DuelServerPreference duelServer;
  DuelServerPreference get effectiveDuelServer => duelServer.effectiveFor();

  AiSettings get aiSettings =>
      AiSettings(useServer233: aiServer233, model: aiModel);

  static const defaults = YgoSettingsState();

  YgoSettingsState copyWith({
    ChainResponseMode? chainResponseMode,
    bool? chainMultiSelect,
    bool? autoMonsterPosition,
    bool? autoSpellTrapPosition,
    bool? spectateJumpToCurrent,
    double? replaySpeedFactor,
    bool? autoHand,
    bool? autoTurnOrder,
    bool? soundEnabled,
    bool? recordDuels,
    bool? symmetricDuelLayout,
    bool? aiServer233,
    AiModel? aiModel,
    DuelRoomRenderer? duelRoomRenderer,
    DuelServerPreference? duelServer,
  }) {
    return YgoSettingsState(
      chainResponseMode: chainResponseMode ?? this.chainResponseMode,
      chainMultiSelect: chainMultiSelect ?? this.chainMultiSelect,
      autoMonsterPosition: autoMonsterPosition ?? this.autoMonsterPosition,
      autoSpellTrapPosition:
          autoSpellTrapPosition ?? this.autoSpellTrapPosition,
      spectateJumpToCurrent:
          spectateJumpToCurrent ?? this.spectateJumpToCurrent,
      replaySpeedFactor: replaySpeedFactor ?? this.replaySpeedFactor,
      autoHand: autoHand ?? this.autoHand,
      autoTurnOrder: autoTurnOrder ?? this.autoTurnOrder,
      soundEnabled: soundEnabled ?? this.soundEnabled,
      recordDuels: recordDuels ?? this.recordDuels,
      symmetricDuelLayout: symmetricDuelLayout ?? this.symmetricDuelLayout,
      aiServer233: aiServer233 ?? this.aiServer233,
      aiModel: aiModel ?? this.aiModel,
      duelRoomRenderer: duelRoomRenderer ?? this.duelRoomRenderer,
      duelServer: duelServer ?? this.duelServer,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is YgoSettingsState &&
      other.chainResponseMode == chainResponseMode &&
      other.chainMultiSelect == chainMultiSelect &&
      other.autoMonsterPosition == autoMonsterPosition &&
      other.autoSpellTrapPosition == autoSpellTrapPosition &&
      other.spectateJumpToCurrent == spectateJumpToCurrent &&
      other.replaySpeedFactor == replaySpeedFactor &&
      other.autoHand == autoHand &&
      other.autoTurnOrder == autoTurnOrder &&
      other.soundEnabled == soundEnabled &&
      other.recordDuels == recordDuels &&
      other.symmetricDuelLayout == symmetricDuelLayout &&
      other.aiServer233 == aiServer233 &&
      other.aiModel == aiModel &&
      other.duelRoomRenderer == duelRoomRenderer &&
      other.duelServer == duelServer;

  @override
  int get hashCode => Object.hash(
    chainResponseMode,
    chainMultiSelect,
    autoMonsterPosition,
    autoSpellTrapPosition,
    spectateJumpToCurrent,
    replaySpeedFactor,
    autoHand,
    autoTurnOrder,
    soundEnabled,
    recordDuels,
    symmetricDuelLayout,
    aiServer233,
    aiModel,
    duelRoomRenderer,
    duelServer,
  );
}
