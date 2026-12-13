/// 直接攻击的冲击方向回归：必须朝「被打的那一侧」。
///
/// 曾经的 bug：恒返回 -Z，于是对方怪兽直接打我时会朝它自己半场冲过去。
library;

import 'package:duel_room3/field/util/direct_attack_anchor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('我方怪兽直接攻击 → 朝对方半场（-Z）', () {
    final anchor = directAttackImpactFor(
      myController: 1,
      attackerZoneKey: '1_4_2',
    );
    expect(anchor.z, lessThan(0), reason: '应当冲向对方牌手');
    expect(anchor.x, 0);
    expect(anchor.y, closeTo(0.8, 1e-6));
  });

  test('对方怪兽直接攻击我 → 朝我方半场（+Z）', () {
    final anchor = directAttackImpactFor(
      myController: 1,
      attackerZoneKey: '0_4_2',
    );
    expect(anchor.z, greaterThan(0), reason: '应当冲向我方牌手，而不是自己半场');
    expect(anchor.y, closeTo(0.8, 1e-6));
  });

  test('换边（myController=0）方向随座位翻转', () {
    expect(
      directAttackImpactFor(myController: 0, attackerZoneKey: '0_4_1').z,
      lessThan(0),
    );
    expect(
      directAttackImpactFor(myController: 0, attackerZoneKey: '1_4_1').z,
      greaterThan(0),
    );
  });
}
