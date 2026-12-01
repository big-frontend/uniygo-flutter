import 'package:duelink/duelink.dart';

import '../models/hud_phase.dart';

/// 协议阶段 → 设计稿 HUD 阶段（`HudPhase`）。
///
/// `idle`（还没收到 `MSG_NEW_PHASE`）没有对应的设计格，归一到抽卡阶段
/// 只为拿到一个合法枚举值；阶段横幅的调用方在 `idle` 时**不播**，
/// 所以不会出现「开局先闪一张 DRAW PHASE」的假过场。
HudPhase hudPhaseOf(DuelPhase phase) => switch (phase) {
  DuelPhase.idle || DuelPhase.dp => HudPhase.draw,
  DuelPhase.sp => HudPhase.standby,
  DuelPhase.m1 => HudPhase.main1,
  DuelPhase.bp => HudPhase.battle,
  DuelPhase.m2 => HudPhase.main2,
  DuelPhase.ep => HudPhase.end,
};

/// 右上 `TURN 04 / BP / 02:14` 的计时段。
///
/// `seconds <= 0` 表示该房间不计时（协议下发 0），显示 `--:--`；
/// 否则补零成 `mm:ss`。超过 99 分钟就让分钟位自然变长——决斗不会打到
/// 那么久，但截断会比显示得难看更糟。
String formatDuelTimer(int seconds) {
  if (seconds <= 0) return '--:--';
  final m = seconds ~/ 60;
  final s = seconds % 60;
  return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}
