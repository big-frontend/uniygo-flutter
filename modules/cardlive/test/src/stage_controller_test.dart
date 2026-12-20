import 'package:cardlive/src/monster_catalog.dart';
import 'package:cardlive/src/stage/stage_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cardlive/src/stage/stage_venue_layout.dart';

void main() {
  test('固定站位满员拒绝添加，退场后复用空位且其他站位不变', () {
    final stage = StageController();
    addTearDown(stage.dispose);
    LiveMonster monster(int i) => LiveMonster(
      id: 'capacity-$i',
      code: 9000000 + i,
      name: 'Monster $i',
      description: '',
      accent: monsterCatalog.first.accent,
    );
    final actors = List.generate(
      StageVenueLayout.capacity,
      (i) => stage.add(monster(i)),
    );
    expect(stage.isFull, isTrue);
    expect(() => stage.add(monster(100)), throwsA(isA<StageFullException>()));
    expect(stage.actors, hasLength(StageVenueLayout.capacity));
    expect(stage.add(monster(0)), same(actors[0]));
    final slots = {for (final actor in actors) actor.id: actor.slot};
    stage.remove(actors[4].id);
    expect(stage.isFull, isFalse);
    final replacement = stage.add(monster(100));
    expect(replacement.slot, actors[4].slot);
    for (final actor in stage.actors.where((a) => a.id != replacement.id)) {
      expect(actor.slot, slots[actor.id]);
    }
  });

  test('同一卡片只能登台一次，退场后允许重新添加', () {
    final stage = StageController();
    addTearDown(stage.dispose);
    final first = stage.add(monsterCatalog.first);
    expect(stage.add(monsterCatalog.first), same(first));
    expect(stage.actors, hasLength(1));
    stage.focus(first.id);
    expect(stage.focusedId, first.id);
    stage.remove(first.id);
    expect(stage.focusedId, isNull);
    expect(stage.add(monsterCatalog.first).id, greaterThan(first.id));
  });

  test('退场或清空后的加载回调不会复活成员，新 ID 不复用', () {
    final stage = StageController();
    addTearDown(stage.dispose);
    final first = stage.add(monsterCatalog.first);
    stage.remove(first.id);
    stage.markReady(first);
    expect(stage.actors, isEmpty);
    final second = stage.add(monsterCatalog.first);
    stage.clear();
    stage.markFailed(second, 'late error');
    expect(stage.actors, isEmpty);
    expect(stage.selectedId, isNull);
    expect(stage.add(monsterCatalog.first).id, greaterThan(second.id));
  });

  test('加载失败可重试，单个失败不影响其他成员', () {
    final stage = StageController();
    addTearDown(stage.dispose);
    final first = stage.add(monsterCatalog.first);
    final second = stage.add(monsterCatalog[1]);
    stage.markFailed(first, 'Cannot load model');
    stage.markReady(second);
    expect(first.status, StageActorStatus.failed);
    expect(second.status, StageActorStatus.ready);
    stage.retry(first.id);
    expect(first.status, StageActorStatus.loading);
    expect(first.error, isNull);
  });
}
