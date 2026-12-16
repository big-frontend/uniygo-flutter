import 'package:biz/duel/states/duel_lp_state.dart';
import 'package:duel_room1/field/components/lp/lp_component.dart';
import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('LpComponent.show 支持显式 anchor，到期后回退默认锚点', () {
    final lp = LpComponent(anchor: Vector2(10, 20));
    lp.show(
      const LpChangeEvent(player: 0, delta: -500, kind: LpChangeKind.damage),
      anchor: Vector2(100, 200),
    );
    expect(lp.position.x, closeTo(100, 1e-6));
    expect(lp.position.y, closeTo(200, 1e-6));

    lp.update(1.4);
    lp.show(
      const LpChangeEvent(player: 0, delta: 300, kind: LpChangeKind.recover),
    );
    expect(lp.position.x, closeTo(10, 1e-6));
    expect(lp.position.y, closeTo(20, 1e-6));
  });
}
