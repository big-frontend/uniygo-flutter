import 'package:biz/duel/states/duel_attack_state.dart';
import 'package:biz/duel/states/duel_board_state.dart';
import 'package:duel_room1/field/duel_field_game.dart';
import 'package:duel_room1/field/vfx/battle_presentation_component.dart';
import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';

class _BattleAnchors extends BattlePresentationComponent {
  Offset? target;
  Offset? defenderAnchor;

  @override
  void syncState({
    required BattlePresentation? presentation,
    required Offset? attacker,
    required Offset? defender,
    required Offset? directTarget,
    required bool inDamageStep,
    required int myController,
  }) {
    target = directTarget;
    defenderAnchor = defender;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final myController in [0, 1]) {
    for (final attacksSelf in [false, true]) {
      test('direct attack targets screen ${attacksSelf ? 'bottom' : 'top'} '
          'center for controller $myController after camera changes', () {
        final game = DuelFieldGame(listenProviders: false);
        final anchors = _BattleAnchors();
        game.battlePresentationComponent = anchors;
        final attackerController = attacksSelf
            ? 1 - myController
            : myController;
        for (final sequence in [0, 4, 5]) {
          game.boardState = DuelBoardState(myController: myController);
          game.attackState = DuelAttackState(
            battlePresentation: BattlePresentation(
              attackerZoneKey: '${attackerController}_4_$sequence',
              defenderZoneKey: null,
              attackerName: 'Attacker',
              defenderName: null,
            ),
          );
          for (final viewport in [Vector2(1200, 800), Vector2(800, 400)]) {
            game.onGameResize(viewport);
            game.camera.viewfinder.position = Vector2(35, -20);
            game.camera.viewfinder.zoom = 1.6;
            game.syncBattlePresentation();
            final target = anchors.target!;
            final screen = game.worldToWidget(Vector2(target.dx, target.dy));
            // 允许 Vector2 转换中远小于一像素的浮点舍入误差。
            expect(screen.dx, closeTo(viewport.x / 2, 1e-4));
            expect(screen.dy, closeTo(attacksSelf ? viewport.y : 0, 1e-4));
          }
        }
      });
    }
  }

  test('monster attack keeps the defender zone anchor', () {
    final game = DuelFieldGame(listenProviders: false);
    final anchors = _BattleAnchors();
    game.battlePresentationComponent = anchors;
    game.onGameResize(Vector2(1200, 800));
    game.attackState = const DuelAttackState(
      battlePresentation: BattlePresentation(
        attackerZoneKey: '0_4_0',
        defenderZoneKey: '1_4_4',
        attackerName: 'Attacker',
        defenderName: 'Defender',
      ),
    );
    game.syncBattlePresentation();
    final position = game.worldPositionForZoneKey('1_4_4')!;
    expect(anchors.defenderAnchor, Offset(position.x, position.y));
    expect(anchors.target, isNull);
  });
}
