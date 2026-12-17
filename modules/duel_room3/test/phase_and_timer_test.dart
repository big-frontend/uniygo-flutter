/// HUD 阶段映射与计时格式化的纯函数测试。
///
/// 正式对局页拿到的相位直接来自协议层 DuelPhase（7 个值，含 idle），
/// 而设计稿 HUD 的阶段序列只有 6 格；displayPhase 负责归一：
/// `idle` 与 `dp` 都落到 `DRAW`（开打前 HUD 不空着），其余一一对应。
library;

import 'package:duel_room3/field/util/hud.dart';
import 'package:duelink/duelink.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:duelink/duelink.dart' show DuelPhase;
import 'package:duel_room3/field/components/phase_rail/phase_rail_geometry.dart';

void main() {
  group('导轨阶段行', () {
    test('6 行顺序 = 设计稿自上而下', () {
      expect(PhaseRailGeometry.phases, [
        DuelPhase.dp,
        DuelPhase.sp,
        DuelPhase.m1,
        DuelPhase.bp,
        DuelPhase.m2,
        DuelPhase.ep,
      ]);
    });

    test('行号与列表顺序一致', () {
      expect(PhaseRailGeometry.phases.map(PhaseRailGeometry.indexOf).toList(), [
        0,
        1,
        2,
        3,
        4,
        5,
      ]);
    });

    test('idle 归到抽卡行，不留空档', () {
      expect(PhaseRailGeometry.indexOf(DuelPhase.idle), 0);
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
