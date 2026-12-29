import 'package:duel_room2/src/scenario.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('同调只消耗手牌骑士和场上的调整，手中的同名调整不变', () {
    final game = RidingScenario();
    expect(game.play(RideCard.knight), isTrue);
    expect(game.field, [RideCard.dragon]);
    expect(game.grave, [RideCard.knight, RideCard.falcon]);
    expect(game.hand, contains(RideCard.falcon));
    expect(game.play(RideCard.knight), isFalse);
    expect(game.grave.length, 2);
    expect(game.speed, 172);
  });

  test('高速魔法扣费，SPC 不足时拒绝召唤并保留手牌', () {
    final game = RidingScenario();
    expect(game.play(RideCard.boost), isTrue);
    expect(game.spc, 1);
    expect(game.play(RideCard.panther), isFalse);
    expect(game.hand, contains(RideCard.panther));
    expect(game.play(RideCard.repair), isTrue);
    expect(game.life, 3700);
    expect(game.play(RideCard.falcon), isTrue);
    expect(game.spc, 4);
    expect(game.play(RideCard.panther), isTrue);
    expect(game.attack, 4000);
  });

  test('结算只允许执行一次，战斗阶段禁止再出牌', () {
    final game = RidingScenario();
    game.attackAll();
    expect(game.rivalLife, 2800);
    game.play(RideCard.knight);
    game.enterBattle();
    expect(game.play(RideCard.boost), isFalse);
    game.attackAll();
    game.attackAll();
    expect(game.phase, RidePhase.result);
    expect(game.rivalLife, 200);
  });

  test('先发动魔法再同调也有攻击加成', () {
    final game = RidingScenario()
      ..play(RideCard.boost)
      ..play(RideCard.knight)
      ..enterBattle()
      ..attackAll();
    expect(game.attack, 3200);
    expect(game.rivalLife, 0);
  });

  test('满场限制手牌，盖卡只消费一次，守备怪兽不造成穿透伤害', () {
    final game = RidingScenario(full: true);
    expect(game.play(RideCard.boost), isFalse);
    expect(game.play(RideCard.panther), isFalse);
    expect(game.activateSet(2), isTrue);
    expect(game.activateSet(2), isFalse);
    expect(game.spc, 1);
    expect(game.bonus, 600);
    expect(game.grave.last, RideCard.boost);
    game.enterBattle();
    expect(game.strike(0, 1), isFalse);
    expect(game.strike(2, 3), isTrue);
    expect(game.opponent.grave.last, RideCard.repair);
    expect(game.rivalLife, 2800);
    expect(game.strike(2, 1), isFalse);
    expect(game.strike(1, 3), isFalse);
    expect(game.strike(1, 1), isTrue);
    expect(game.rivalLife, 2400);
  });
  test('低攻击力与相同攻击力按列送墓，保留同名怪兽位置', () {
    final game = RidingScenario(full: true)..enterBattle();
    expect(game.strike(1, 1), isTrue);
    expect(game.life, 3000);
    expect(game.me.monsters[1], isNull);
    expect(game.strike(3, 1), isTrue);
    expect(game.me.monsters[3], isNull);
    expect(game.opponent.monsters[1], isNull);
    expect(game.opponent.monsters[0], RideCard.falcon);
    expect(game.opponent.monsters[4], RideCard.falcon);
    expect(game.strike(2, 0), isTrue);
    expect(game.opponent.monsters[4], RideCard.falcon);
    expect(game.phase, RidePhase.result);
    expect(game.strike(2, 4), isFalse);
  });
}
