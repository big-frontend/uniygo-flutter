/// 立牌离场 / 受击演出的时间轴断言（设计稿 `03 动效时间轴` 第 02、07 行）。
///
/// 这两条轨迹都是纯补间运算（[CardStandee.tweens] 是纯 Dart 的
/// [TweenEngine3D]），不挂 Game 也能逐帧推进，所以期望值直接由设计稿
/// 的毫秒数 + 缓动公式推出，桩死「时长被别人改回去」这类回归。
///
/// 容差统一用 `1e-5`：`Vector3` 底层是 `Float32List`（单精度），
/// 0.58 存进去就变成 0.5799999833106995，`1e-9` 级别永远失败。
library;

import 'package:duel_room3/field/components/card_standee.dart';
import 'package:duel_room3/field/models/standee_state.dart';
import 'package:duel_room3/field/models/field_layout.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart';

CardStandee standeeAt(Vector3 at) {
  final standee = CardStandee(
    slotId: '0_4_0',
    code: 89631139,
    cardPosition: posFaceupAttack,
    role: ZoneRole.monster,
  );
  standee.position.setFrom(at);
  return standee;
}

void main() {
  group('送墓（02 行）', () {
    test('240ms 抛物线：半程抬到弧顶，落地缩到 60%', () {
      var from = Vector3(0, 0.58, 1);
      var to = Vector3(3, 0.58, 1);
      final standee = standeeAt(from);
      var landed = false;

      standee.playExit(
        StandeeExit.grave,
        to,
        onDone: () => landed = true,
      );

      // 半程（120ms）：easeOutCubic(0.5) = 0.875 的横向位移，
      // 叠加 4·arc·0.5·0.5 的弧高（设计稿 f10 规格块：120px）。
      standee.tweens.tick(0.12);
      expect(landed, isFalse);
      expect(standee.position.x, closeTo(3 * 0.875, 1e-5));
      expect(
        standee.position.y,
        closeTo(
          from.y + 120 / Field3DLayout.designPxPerUnit,
          1e-5,
        ),
      );

      // 再 120ms 落地
      standee.tweens.tick(0.12);
      expect(landed, isTrue);
      expect(standee.position.x, closeTo(to.x, 1e-5));
      expect(standee.position.y, closeTo(to.y, 1e-5));
      expect(standee.scale.x, closeTo(0.60, 1e-5));
    });

    test('离场演出中不重复触发（exiting 守卫）', () {
      final standee = standeeAt(Vector3(0, 0.58, 1));
      standee.playExit(StandeeExit.grave, Vector3(3, 0.58, 1));
      expect(standee.exiting, isTrue);
      // 第二次调用直接返回，不叠加第二条位移补间
      standee.playExit(StandeeExit.deck, Vector3(-3, 0.58, 2));
      standee.tweens.tick(0.24);
      expect(standee.position.x, closeTo(3, 1e-5));
    });
  });

  group('受击滑退（07 行「命中 220ms」）', () {
    test('沿受击方向顶开后在 220ms 内回到原位', () {
      var base = Vector3(0, 0.58, -1);
      final standee = standeeAt(base);

      standee.shove(Vector3(1, 0, 0)); // 沿 +X 被顶开 0.30

      // 半程（110ms）：sin(π/2) = 1，位移取满
      standee.tweens.tick(0.11);
      expect(standee.position.x, closeTo(base.x + 0.30, 1e-5));
      expect(standee.position.z, closeTo(base.z, 1e-5));

      // 再 110ms 收住，严格回到起点
      standee.tweens.tick(0.11);
      expect(standee.position.x, closeTo(base.x, 1e-5));
      expect(standee.position.z, closeTo(base.z, 1e-5));
    });

    test('方向向量会被投影到水平面（不受 y 分量影响）', () {
      final standee = standeeAt(Vector3(0, 0.58, 0));
      // 竖直方向的受击向量没有水平分量：直接忽略，不动
      standee.shove(Vector3(0, 5, 0));
      standee.tweens.tick(0.11);
      expect(standee.position.y, closeTo(0.58, 1e-5));
      expect(standee.position.x, closeTo(0, 1e-5));
    });

    test('离场中的立牌不再叠加滑退补间', () {
      final standee = standeeAt(Vector3(0, 0.58, 1));
      standee.playExit(StandeeExit.grave, Vector3(3, 0.58, 1));
      standee.shove(Vector3(1, 0, 0));
      standee.tweens.tick(0.24);
      // 只走了送墓轨迹，没有被滑退的 sin 曲线带偏
      expect(standee.position.x, closeTo(3, 1e-5));
    });
  });
}
