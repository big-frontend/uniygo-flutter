import 'package:biz/duel/states/field_card.dart';
import 'package:duel_room3/field/components/zone/zone_grid_component.dart';
import 'package:duel_room3/field/models/field_layout.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const monster = FieldCard(
    code: 100,
    controller: 0,
    zone: 4,
    sequence: 0,
    position: 1,
    level: 4,
    attack: 2500,
    defense: 2000,
    overlayCount: 2,
  );
  late ZoneGridComponent grid;
  setUp(() => grid = ZoneGridComponent(slots: Field3DLayout.buildSlots(0)));
  void sync(FieldCard card) =>
      grid.applySnapshot({card.zoneKey: card}, animateAdded: false);

  test('主怪兽区素材数随快照更新，清零时移除角标', () {
    sync(monster);
    final card = grid.at(monster.zoneKey)!;
    expect(card.count, 2);
    sync(monster.copyWith(overlayCount: 0));
    expect(card.count, isNull);
  });

  test('仅等级、阶级、连接值或基础攻守变化也刷新角标', () {
    sync(monster);
    final card = grid.at(monster.zoneKey)!;
    expect(card.visibleKind, '★4');
    expect(card.visibleStatsLabel, '2500/2000');
    sync(monster.copyWith(level: 5));
    expect(card.visibleKind, '★5');
    expect(card.visibleStatsLabel, '2500/2000');
    sync(monster.copyWith(level: 5, rank: 3));
    expect(card.visibleKind, '阶3');
    expect(card.visibleStatsLabel, '2500/2000');
    sync(monster);
    final link = monster.copyWith(link: 2);
    sync(link);
    expect(card.visibleKind, 'LINK2');
    expect(card.visibleStatsLabel, '2500/2000');
    sync(link.copyWith(baseAttack: 2000));
    expect(card.visibleKind, 'LINK2');
    expect(card.visibleStatsLabel, '2500↑/2000');
    sync(link.copyWith(baseAttack: 2000, baseDefense: 2500));
    expect(card.visibleKind, 'LINK2');
    expect(card.visibleStatsLabel, '2500↑/2000↓');
    sync(link.copyWith(code: 0));
    expect(card.visibleKind, isNull);
    expect(card.visibleStatsLabel, isNull);
  });

  test('魔陷区刻度独立更新，里侧和未知卡隐藏刻度', () {
    final spell = monster.copyWith(
      zone: 8,
      overlayCount: 0,
      lscale: 1,
      rscale: 5,
    );
    sync(spell);
    final card = grid.at(spell.zoneKey)!;
    expect(card.statsVisible, isFalse);
    expect(card.visibleScales, '1/5');
    sync(spell.copyWith(lscale: 3));
    expect(card.visibleScales, '3/5');
    sync(spell.copyWith(lscale: 3, rscale: 7));
    expect(card.visibleScales, '3/7');
    sync(spell.copyWith(position: 8));
    expect(card.visibleScales, isNull);
    sync(spell);
    expect(card.visibleScales, '1/5');
    sync(spell.copyWith(code: 0));
    expect(card.visibleScales, isNull);
  });
}
