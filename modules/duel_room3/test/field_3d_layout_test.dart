import 'dart:math' as math;

import 'package:duel_room3/field/models/field_layout.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart';
import 'package:duelink/duelink.dart'
    show
        POS_FACEUP_ATTACK,
        POS_FACEDOWN_ATTACK,
        POS_FACEUP_DEFENSE,
        POS_FACEDOWN_DEFENSE;

/// 与 flame_3d `CameraComponent3D` 同构的投影：返回 NDC 坐标。
///
/// view 基：right = forward × up、up' = right × forward；
/// projection：ndcX = x/(z·tan·aspect)、ndcY = y/(z·tan)。
({double x, double y}) _project(Vector3 p, double aspect, double fovY) {
  final pos = Field3DLayout.defaultCameraPosition;
  final fwd = (Field3DLayout.defaultCameraTarget - pos)..normalize();
  final right = fwd.cross(Vector3(0, 1, 0))..normalize();
  final up = right.cross(fwd);
  final v = p - pos;
  final tan = math.tan(fovY * math.pi / 180 / 2);
  final z = v.dot(fwd);
  return (x: v.dot(right) / (z * tan * aspect), y: v.dot(up) / (z * tan));
}

void main() {
  group('Field3DLayout.buildSlots', () {
    test('生成 32 个卡槽', () {
      expect(Field3DLayout.buildSlots(0), hasLength(32));
      expect(Field3DLayout.buildSlots(1), hasLength(32));
    });

    test('己方/对方槽位 key 按 myController 镜像', () {
      final slots = Field3DLayout.buildSlots(0);
      final selfM1 = slots.firstWhere((s) => s.label == 'self_m_0');
      expect(selfM1.slotKeys, ['0_4_0']);
      final oppM1 = slots.firstWhere((s) => s.label == 'opp_m_0');
      expect(oppM1.slotKeys, ['1_4_0']);
      // myController=1 时交换
      final swapped = Field3DLayout.buildSlots(1);
      expect(swapped.firstWhere((s) => s.label == 'self_m_0').slotKeys, [
        '1_4_0',
      ]);
    });

    test('EMZ 槽位携带双方 key，序列镜像（与 duel_room1 语义一致）', () {
      final slots = Field3DLayout.buildSlots(0);
      final emz1 = slots.firstWhere((s) => s.label == 'emz_1');
      expect(emz1.slotKeys, ['0_4_5', '1_4_6']);
      final emz2 = slots.firstWhere((s) => s.label == 'emz_2');
      expect(emz2.slotKeys, ['0_4_6', '1_4_5']);
    });

    test('行位置：己方在 +Z，对方在 -Z，EMZ 在 0', () {
      final slots = Field3DLayout.buildSlots(0);
      expect(
        slots.firstWhere((s) => s.label == 'self_m_0').center.z,
        closeTo(Field3DLayout.monsterRowZ, 1e-5),
      );
      expect(
        slots.firstWhere((s) => s.label == 'opp_m_0').center.z,
        closeTo(-Field3DLayout.monsterRowZ, 1e-5),
      );
      expect(slots.firstWhere((s) => s.label == 'emz_1').center.z, 0);
      expect(
        slots.firstWhere((s) => s.label == 'self_st_0').center.z,
        closeTo(Field3DLayout.spellTrapRowZ, 1e-5),
      );
      expect(
        slots.firstWhere((s) => s.label == 'opp_st_0').center.z,
        closeTo(-Field3DLayout.spellTrapRowZ, 1e-5),
      );
    });

    test('所有槽位 x/z 不重叠', () {
      final slots = Field3DLayout.buildSlots(0);
      final seen = <String>{};
      for (final s in slots) {
        final k = '${s.center.x.toStringAsFixed(3)}_${s.center.z}';
        expect(seen.add(k), isTrue, reason: '槽位 ${s.label} 坐标重叠');
      }
    });

    test('设计稿 F14：7 列 × 5 行世界等宽，场地 7×5', () {
      expect(Field3DLayout.cols, 7);
      expect(Field3DLayout.rows, 5);
      expect(Field3DLayout.fieldW, closeTo(7, 1e-9));
      expect(Field3DLayout.fieldD, closeTo(5, 1e-9));

      final slots = Field3DLayout.buildSlots(0);
      expect(slots.map((s) => s.column).toSet(), {0, 1, 2, 3, 4, 5, 6});
      expect(slots.map((s) => s.row).toSet(), {0, 1, 2, 3, 4});
      for (final s in slots) {
        expect(s.center.x.abs() <= 3 + 1e-9, isTrue);
        expect(s.center.z.abs() <= 2 + 1e-9, isTrue);
      }
    });

    test('卡位格内 62%×90%，侧区 84%×90%（F00 实测侧区更宽）', () {
      final slots = Field3DLayout.buildSlots(0);
      final monster = slots.firstWhere((s) => s.label == 'self_m_0');
      final deck = slots.firstWhere((s) => s.label == 'self_deck');
      // Vector2 内部是 float32，0.62 会存成 0.6200000047，容差按 1e-6 给。
      expect(Field3DLayout.slotFootprint(monster).x, closeTo(0.62, 1e-6));
      expect(Field3DLayout.slotFootprint(monster).y, closeTo(0.90, 1e-6));
      expect(Field3DLayout.slotFootprint(deck).x, closeTo(0.84, 1e-6));
      expect(Field3DLayout.slotFootprint(deck).y, closeTo(0.90, 1e-6));
      expect(monster.isSideZone, isFalse);
      expect(deck.isSideZone, isTrue);
    });
  });

  group('立牌姿态', () {
    test('怪兽区：攻击表示不横置，守备表示横置 90°', () {
      expect(
        Field3DLayout.cardYaw(POS_FACEUP_ATTACK, isMonsterZone: true),
        0.0,
      );
      expect(
        Field3DLayout.cardYaw(POS_FACEDOWN_ATTACK, isMonsterZone: true),
        0.0,
      );
      expect(
        Field3DLayout.cardYaw(POS_FACEUP_DEFENSE, isMonsterZone: true),
        closeTo(-1.5708, 1e-3),
      );
      expect(
        Field3DLayout.cardYaw(POS_FACEDOWN_DEFENSE, isMonsterZone: true),
        closeTo(-1.5708, 1e-3),
      );
    });

    test('魔陷区/场地魔法区：里侧盖放也恒竖放，永不横置', () {
      // 盖放的魔法/陷阱在 biz 里同样是 POS_FACEDOWN_DEFENSE，
      // 但它不是怪兽，桌面内不能转 90°。
      expect(
        Field3DLayout.cardYaw(POS_FACEDOWN_DEFENSE, isMonsterZone: false),
        0.0,
      );
      expect(
        Field3DLayout.cardYaw(POS_FACEUP_DEFENSE, isMonsterZone: false),
        0.0,
      );
    });

    test('对方侧朝向再翻 180°：任意姿态都与己方互为点对称', () {
      double yaw(int position, {required bool faceOpponent}) =>
          Field3DLayout.orientedCardYaw(
            position,
            isMonsterZone: true,
            faceOpponent: faceOpponent,
          );

      expect(
        yaw(POS_FACEUP_ATTACK, faceOpponent: true),
        closeTo(math.pi, 1e-6),
      );
      expect(
        yaw(POS_FACEUP_DEFENSE, faceOpponent: true),
        closeTo(math.pi / 2, 1e-3),
      );

      // 对方 = 我方 + π：攻击表示 0→π、守备表示 −π/2→+π/2。
      for (final position in [
        POS_FACEUP_ATTACK,
        POS_FACEDOWN_ATTACK,
        POS_FACEUP_DEFENSE,
        POS_FACEDOWN_DEFENSE,
      ]) {
        final self = yaw(position, faceOpponent: false);
        final opp = yaw(position, faceOpponent: true);
        expect(opp - self, closeTo(math.pi, 1e-6));
      }
    });

    test('role → 是否怪兽区（EMZ 也算怪兽区）', () {
      expect(Field3DLayout.isMonsterRole(ZoneRole.monster), isTrue);
      expect(Field3DLayout.isMonsterRole(ZoneRole.extraMonster), isTrue);
      expect(Field3DLayout.isMonsterRole(ZoneRole.spellTrap), isFalse);
      expect(Field3DLayout.isMonsterRole(ZoneRole.fieldSpell), isFalse);
      expect(Field3DLayout.isMonsterRole(ZoneRole.deck), isFalse);
      expect(Field3DLayout.isMonsterRole(ZoneRole.extra), isFalse);
      expect(Field3DLayout.isMonsterRole(ZoneRole.grave), isFalse);
      expect(Field3DLayout.isMonsterRole(ZoneRole.banish), isFalse);
    });

    test('里侧判定', () {
      expect(Field3DLayout.isFacedown(POS_FACEUP_ATTACK), isFalse);
      expect(Field3DLayout.isFacedown(POS_FACEUP_DEFENSE), isFalse);
      expect(Field3DLayout.isFacedown(POS_FACEDOWN_ATTACK), isTrue);
      expect(Field3DLayout.isFacedown(POS_FACEDOWN_DEFENSE), isTrue);
    });

    test('守备判定只看表示形式（对方朝向翻转不影响拾取横置）', () {
      expect(Field3DLayout.isDefensePosition(POS_FACEUP_ATTACK), isFalse);
      expect(Field3DLayout.isDefensePosition(POS_FACEDOWN_ATTACK), isFalse);
      expect(Field3DLayout.isDefensePosition(POS_FACEUP_DEFENSE), isTrue);
      expect(Field3DLayout.isDefensePosition(POS_FACEDOWN_DEFENSE), isTrue);
    });

    test('只有怪兽区守备才横置：盖放魔陷仍竖放（拾取宽深不互换）', () {
      expect(
        Field3DLayout.isRotatedOnTable(POS_FACEUP_DEFENSE, ZoneRole.monster),
        isTrue,
      );
      expect(
        Field3DLayout.isRotatedOnTable(
          POS_FACEUP_DEFENSE,
          ZoneRole.extraMonster,
        ),
        isTrue,
      );
      expect(
        Field3DLayout.isRotatedOnTable(
          POS_FACEDOWN_DEFENSE,
          ZoneRole.spellTrap,
        ),
        isFalse,
      );
      expect(
        Field3DLayout.isRotatedOnTable(
          POS_FACEDOWN_DEFENSE,
          ZoneRole.fieldSpell,
        ),
        isFalse,
      );
      expect(
        Field3DLayout.isRotatedOnTable(POS_FACEUP_ATTACK, ZoneRole.monster),
        isFalse,
      );
    });
  });

  group('画幅自适应：竖向锁定设计画幅，宽度交给竞技场背景', () {
    // 场地四角（y=0）
    final frontRight = Vector3(
      Field3DLayout.fieldW / 2,
      0,
      Field3DLayout.fieldD / 2,
    );
    final backRight = Vector3(
      Field3DLayout.fieldW / 2,
      0,
      -Field3DLayout.fieldD / 2,
    );

    test('16:9 画幅下前缘宽 1180/1600、竖直占 588/900（F14 硬约束）', () {
      const aspect = 16 / 9;
      final fov = Field3DLayout.fovYForAspect(aspect);
      expect(fov, closeTo(Field3DLayout.defaultFovY, 0.02));

      final front = _project(frontRight, aspect, fov);
      final back = _project(backRight, aspect, fov);
      // 前缘半宽 = 590/800 = 0.7375（F14 实测 1180/1600）
      expect(front.x, closeTo(1180 / 1600, 2e-3));
      // 竖直占比 = 588.1/900 = 0.6534
      expect((back.y - front.y) / 2, closeTo(588.1 / 900, 2e-3));
      // 梯形透视比：后缘/前缘 = 794/1180
      expect(back.x / front.x, closeTo(794 / 1180, 2e-3));
    });

    test('20:9 手机画幅：竖直占比与上下位置不变，只是两侧多露背景', () {
      const aspect = 20 / 9; // 2400×1080
      final fov = Field3DLayout.fovYForAspect(aspect);
      // 竖向取景锁定在设计画幅上，fovY 不随 aspect 变
      expect(fov, closeTo(Field3DLayout.defaultFovY, 1e-9));

      final front = _project(frontRight, aspect, fov);
      final back = _project(backRight, aspect, fov);
      // 竖直占比仍是 588.1/900 —— 与 16:9 完全一致（场地不随画幅放大）
      expect((back.y - front.y) / 2, closeTo(588.1 / 900, 2e-3));
      // 前缘水平占比按画幅比缩小：0.7375 × (16/9) / (20/9) = 0.59
      expect(front.x, closeTo(0.7375 * (16 / 9) / (20 / 9), 2e-3));
      // 梯形透视比与画幅无关
      expect(back.x / front.x, closeTo(794 / 1180, 2e-3));
    });

    test('任何画幅都保持设计稿的竖向取景与 65.3% 占地', () {
      for (final aspect in [1.4, 16 / 9, 1.9, 2.22, 2.6, 3.06, 4.0]) {
        expect(
          Field3DLayout.fovYForAspect(aspect),
          closeTo(Field3DLayout.defaultFovY, 1e-9),
        );
        expect(
          Field3DLayout.fieldHeightFraction(aspect),
          closeTo(Field3DLayout.designFieldHeightFraction, 1e-9),
        );
      }
      // 异常 aspect 不崩、也回设计值
      expect(
        Field3DLayout.fovYForAspect(0),
        closeTo(Field3DLayout.defaultFovY, 1e-9),
      );
      expect(
        Field3DLayout.fovYForAspect(double.nan),
        closeTo(Field3DLayout.defaultFovY, 1e-9),
      );
    });
  });

  group('手牌扇形落点（08 行「开场 5 张飞入」）', () {
    test('5 张牌左右对称展开，中心最高（凸弧）', () {
      final targets = [
        for (var i = 0; i < 5; i++)
          Field3DLayout.handFanTarget(i, 5, self: true),
      ];
      // 对称：i 与 4-i 绕中心互为镜像
      for (var i = 0; i < 2; i++) {
        expect(targets[i].x, closeTo(-targets[4 - i].x, 1e-6));
        expect(targets[i].y, lessThan(targets[4 - i].y));
      }
      expect(targets[2].x, closeTo(0, 1e-6));
      // 手牌是**平铺**的，所以扇形的凸弧落在 Z 上：中心那张最"靠里"
      // （z 更负），两侧递减，最外侧回到基准 z；Y 按叠牌次序微抬，避免共面闪烁。
      final base = Field3DLayout.handFanBase(self: true);
      expect(targets[2].z, lessThan(targets[1].z));
      expect(targets[1].z, lessThan(targets[0].z));
      expect(targets[0].z, closeTo(base.z, 1e-6));
      expect(
        targets[2].y,
        closeTo(base.y + Field3DLayout.handStagger / 2, 1e-6),
      );
      // 横向间距 = 手牌自然卡心间距 87px × handUnit
      expect(
        targets[3].x - targets[2].x,
        closeTo(87 * Field3DLayout.handUnit, 1e-6),
      );
    });

    test('单张/越界下标不崩，落在扇形中心', () {
      final base = Field3DLayout.handFanBase(self: true);
      expect(Field3DLayout.handFanTarget(0, 1, self: true), base);
      expect(Field3DLayout.handFanTarget(0, 0, self: true), base);
      // count=2 时 index 越界按端点夹取
      expect(
        Field3DLayout.handFanTarget(9, 2, self: true).x,
        closeTo(Field3DLayout.handFanTarget(1, 2, self: true).x, 1e-6),
      );
    });

    test('对方侧落在画面上方（-Z），且横向左右镜像', () {
      final mine = Field3DLayout.handFanTarget(0, 5, self: true);
      final theirs = Field3DLayout.handFanTarget(0, 5, self: false);
      expect(mine.z, greaterThan(0));
      expect(theirs.z, lessThan(0));
      // 下标 0：我方在左（负 X），对方在右（正 X）。
      expect(mine.x, lessThan(0));
      expect(theirs.x, closeTo(2 * 58 * Field3DLayout.handUnit, 1e-6));
      expect(
        theirs.x,
        closeTo(-Field3DLayout.handFanTarget(4, 5, self: false).x, 1e-6),
      );
    });

    test('落点必须投影在画幅内（不能飞出上下边缘）', () {
      // 2400×1080 真机视口：己方手牌扇形占 y≈790..960，对方占 y≈0..90。
      // 旧基准点 (0,1.0,3.4)/(0,1.4,-3.4) 投影到 y=1056 / -153，
      // 整段 08 行都在画幅外——这条断言就是那次回归的护栏。
      const w = 2400.0;
      const h = 1080.0;
      double px(double ndc) => (ndc + 1) / 2 * w;
      double py(double ndc) => (1 - ndc) / 2 * h;

      for (final self in [true, false]) {
        final base = Field3DLayout.handFanBase(self: self);
        final ndc = _project(base, w / h, Field3DLayout.defaultFovY);
        expect(px(ndc.x), closeTo(1200, 120));
        final y = py(ndc.y);
        expect(y, greaterThan(0), reason: '落点在画幅上边缘之外');
        expect(y, lessThan(h), reason: '落点在画幅下边缘之外');
        // 己方落进底部手牌区、对方落进顶部手牌区
        if (self) {
          expect(y, inInclusiveRange(h * 0.70, h));
        } else {
          expect(y, inInclusiveRange(0, h * 0.30));
        }
      }

      // 5 张牌的最外侧槽位同样不能越界
      for (final self in [true, false]) {
        final edge = Field3DLayout.handFanTarget(0, 5, self: self);
        final ndc = _project(edge, w / h, Field3DLayout.defaultFovY);
        expect(px(ndc.x), inInclusiveRange(0, w));
        expect(py(ndc.y), inInclusiveRange(0, h));
      }
    });
  });
}
