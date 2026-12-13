import 'package:vector_math/vector_math.dart';

/// 直接攻击（没有目标怪）时的冲击点：**朝被打的那一侧**。
///
/// 3D 场地座位方向固定：我方在 +Z、对方在 -Z。以前这里恒返回 -Z，导致
/// 「对方怪兽直接打我」时它朝自己那半场冲过去，看起来像打空/在自残。
Vector3 directAttackImpactFor({
  required int myController,
  required String attackerZoneKey,
}) {
  final attackerIsSelf = attackerZoneKey.startsWith(
    myController.toString() + '_',
  );
  // 0.8 的高度是「牌手胸口」：再高光束会顶出画面，再低会埋进地砖。
  return Vector3(0, 0.8, attackerIsSelf ? -2.4 : 2.4);
}
