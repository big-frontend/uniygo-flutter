import 'package:biz/duel/models/field_card.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const base = FieldCard(
    code: 89631139,
    controller: 0,
    zone: 0x04,
    sequence: 0,
  );

  test('withCounter 累加/移除，归零删除 key', () {
    var card = base.withCounter(0x10, 2);
    expect(card.counters, {0x10: 2});
    card = card.withCounter(0x10, 1);
    expect(card.counters, {0x10: 3});
    card = card.withCounter(0x10, -3);
    expect(card.counters, isEmpty);
  });

  test('withCounter 不修改原卡（不可变快照）', () {
    final card = base.withCounter(0x10, 1);
    expect(base.counters, isEmpty);
    expect(card.counters, {0x10: 1});
  });

  test('copyWith 未传 counters 时保留原值', () {
    final card = base.withCounter(0x10, 2);
    final moved = card.copyWith(position: 0x8);
    expect(moved.counters, {0x10: 2});
  });
}
