/// 决斗阶段（设计稿右侧导轨的 6 格 + 阶段横幅的大标题）。
///
/// 这是**呈现层**的阶段枚举，与协议枚举 `DuelPhase` 解耦：映射在
/// `util/hud_phase_map.dart`。设计稿只有这 6 格，协议里多出来的状态
/// （`idle`）在映射时被归到抽卡阶段。
library;

enum HudPhase { draw, standby, main1, battle, main2, end }

extension HudPhaseLabel on HudPhase {
  /// 英文缩写（导轨主字）。
  String get code => switch (this) {
    HudPhase.draw => 'DP',
    HudPhase.standby => 'SP',
    HudPhase.main1 => 'M1',
    HudPhase.battle => 'BP',
    HudPhase.main2 => 'M2',
    HudPhase.end => 'EP',
  };

  /// 中文副标。
  String get label => switch (this) {
    HudPhase.draw => '抽卡',
    HudPhase.standby => '准备',
    HudPhase.main1 => '主要1',
    HudPhase.battle => '战斗',
    HudPhase.main2 => '主要2',
    HudPhase.end => '结束',
  };

  /// 阶段全称（导轨表头副行用）。
  String get fullLabel => switch (this) {
    HudPhase.draw => '抽卡阶段',
    HudPhase.standby => '准备阶段',
    HudPhase.main1 => '主要阶段 1',
    HudPhase.battle => '战斗阶段',
    HudPhase.main2 => '主要阶段 2',
    HudPhase.end => '结束阶段',
  };

  /// 阶段英文全称（阶段横幅的大标题，设计稿写作 `L4a BATTLE PHASE`
  /// ——`L4a` 是浮层层级标注，不是文案）。
  String get englishLabel => switch (this) {
    HudPhase.draw => 'DRAW PHASE',
    HudPhase.standby => 'STANDBY PHASE',
    HudPhase.main1 => 'MAIN PHASE 1',
    HudPhase.battle => 'BATTLE PHASE',
    HudPhase.main2 => 'MAIN PHASE 2',
    HudPhase.end => 'END PHASE',
  };
}
