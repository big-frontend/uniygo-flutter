/// HUD 阶段映射与计时格式化的纯函数测试。
///
/// 正式对局页拿到的相位来自协议层 [DuelPhase]（7 个值，含 `idle`），
/// 而设计稿 HUD 的阶段序列只有 6 格 [HudPhase]。`hudPhaseOf` 负责归一：
/// `idle` 与 `dp` 都落到 `DRAW`（开打前 HUD 不空着），其余一一对应。
library;

import 'package:duel_room3/field/util/hud_phase_map.dart';
import 'package:duelink/duelink.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:duel_room3/field/models/hud_phase.dart';

void main() {
  group('hudPhaseOf', () {
    test('六个回合相位逐一映射到同名 HUD 阶段', () {
      expect(hudPhaseOf(DuelPhase.dp), HudPhase.draw);
      expect(hudPhaseOf(DuelPhase.sp), HudPhase.standby);
      expect(hudPhaseOf(DuelPhase.m1), HudPhase.main1);
      expect(hudPhaseOf(DuelPhase.bp), HudPhase.battle);
      expect(hudPhaseOf(DuelPhase.m2), HudPhase.main2);
      expect(hudPhaseOf(DuelPhase.ep), HudPhase.end);
    });

    test('idle 归一到 draw，不留下空档', () {
      expect(hudPhaseOf(DuelPhase.idle), HudPhase.draw);
    });

    test('映射是满射：HudPhase 每一格都有相位能落到', () {
      final reached = DuelPhase.values.map(hudPhaseOf).toSet();
      expect(reached, HudPhase.values.toSet());
    });
  });

  group('formatDuelTimer', () {
    test('0 与负数显示占位符（未开计时）', () {
      expect(formatDuelTimer(0), '--:--');
      expect(formatDuelTimer(-5), '--:--');
    });

    test('分秒补零到两位', () {
      expect(formatDuelTimer(1), '00:01');
      expect(formatDuelTimer(9), '00:09');
      expect(formatDuelTimer(59), '00:59');
      expect(formatDuelTimer(60), '01:00');
      expect(formatDuelTimer(61), '01:01');
    });

    test('超过一小时不进位到小时，分钟继续累加', () {
      expect(formatDuelTimer(3599), '59:59');
      expect(formatDuelTimer(3600), '60:00');
    });
  });
}
