import 'package:biz/duel/states/field_card.dart';
import 'package:duel_room3/field/components/zone/card_diff.dart';
import 'package:flutter_test/flutter_test.dart';

FieldCard card(
  String key,
  int code, {
  int position = 1,
  int overlay = 0,
  int? attack,
  int? defense,
}) {
  final parts = key.split('_').map(int.parse).toList();
  return FieldCard(
    code: code,
    controller: parts[0],
    zone: parts[1],
    sequence: parts[2],
    position: position,
    overlayCount: overlay,
    attack: attack,
    defense: defense,
  );
}

void main() {
  test('空 → 有：全部 added', () {
    final diff = diffFieldCards({}, {'0_4_0': card('0_4_0', 1000)});
    expect(diff.added.keys, ['0_4_0']);
    expect(diff.removed, isEmpty);
    expect(diff.updated, isEmpty);
  });

  test('消失 → removed；内容变化 → updated；不变 → 不在 diff 中', () {
    final prev = {
      '0_4_0': card('0_4_0', 1000),
      '0_4_1': card('0_4_1', 2000),
      '1_4_0': card('1_4_0', 3000),
    };
    final next = {
      '0_4_0': card('0_4_0', 1000), // 不变
      '0_4_1': card('0_4_1', 2000, position: 4), // 改守备
    };
    final diff = diffFieldCards(prev, next);
    // removed 带视图（离场轨迹要沿用原卡号/表示形式）
    expect(diff.removed.keys, ['1_4_0']);
    expect(diff.removed['1_4_0']!.code, 3000);
    expect(diff.updated.keys, ['0_4_1']);
    expect(diff.added, isEmpty);
  });

  test('指示物变化 → updated（触发卡面角标刷新）', () {
    final prev = {'0_4_0': card('0_4_0', 1000)};
    final next = {'0_4_0': card('0_4_0', 1000).withCounter(0x10, 2)};
    final diff = diffFieldCards(prev, next);
    expect(diff.updated.keys, ['0_4_0']);
    expect(diff.updated['0_4_0']!.counters, {0x10: 2});
  });

  test('同 key 同内容新实例 → isEmpty（快照短路语义）', () {
    final prev = {'0_4_0': card('0_4_0', 1000, overlay: 2)};
    final next = {'0_4_0': card('0_4_0', 1000, overlay: 2)};
    expect(diffFieldCards(prev, next).isEmpty, isTrue);
  });

  test('攻守数值变化 → updated（触发 ATK/DEF 角标刷新）', () {
    final prev = {'0_4_0': card('0_4_0', 1000, attack: 1800, defense: 1200)};
    final next = {'0_4_0': card('0_4_0', 1000, attack: 2500, defense: 1200)};
    final diff = diffFieldCards(prev, next);
    expect(diff.updated.keys, ['0_4_0']);
    expect(diff.updated['0_4_0']!.attack, 2500);
  });
}
