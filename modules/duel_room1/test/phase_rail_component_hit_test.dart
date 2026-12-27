import 'package:duel_room1/field/components/phase_rail/phase_rail_component.dart';
import 'package:flame_riverpod/flame_riverpod.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:duel_room1/field/components/phase_rail/phase_rail_layout.dart';
import 'package:duel_room1/field/duel_field_game.dart';
import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _TapProbe extends PositionComponent with TapCallbacks {
  _TapProbe(Vector2 center)
    : super(
        position: center,
        size: Vector2.all(20),
        anchor: Anchor.center,
        priority: 100,
      );

  int taps = 0;

  @override
  void onTapUp(TapUpEvent event) {
    taps++;
  }
}

Widget _gameHost(DuelFieldGame game, {Size? size}) {
  final widget = RiverpodAwareGameWidget<DuelFieldGame>(
    key: GlobalKey<RiverpodAwareGameWidgetState<DuelFieldGame>>(),
    game: game,
  );
  return ProviderScope(
    child: size == null
        ? widget
        : SizedBox(width: size.width, height: size.height, child: widget),
  );
}

void main() {
  test('containsLocalPoint includes low-zoom 44dp action hit area', () async {
    final game = DuelFieldGame(listenProviders: false);
    game.onGameResize(Vector2(800, 600));
    await game.onLoad();
    game.camera.viewfinder.zoom = 0.4;

    final rail = PhaseRailComponent();
    await game.world.add(rail);
    await game.ready();

    final centerY =
        rail.size.y / 2 -
        PhaseRailLayout.centerShift +
        PhaseRailLayout.pillCenterY(3);
    final insideExpanded = Vector2(rail.size.x + 10, centerY);
    final outsideExpanded = Vector2(rail.size.x + 51, centerY);

    expect(insideExpanded.x, greaterThan(rail.size.x));
    expect(rail.containsLocalPoint(insideExpanded), isTrue);
    expect(rail.containsLocalPoint(outsideExpanded), isFalse);
  });

  test('event lookup rejects the adjacent board-side overlap point', () async {
    final game = DuelFieldGame(listenProviders: false);
    game.onGameResize(Vector2(800, 600));
    await game.onLoad();
    game.camera.viewfinder.zoom = 0.4;

    final rail = PhaseRailComponent();
    await game.world.add(rail);
    await game.ready();

    final adjacentBoardPoint = Vector2(
      DuelFieldLayout.lastColX + DuelFieldLayout.slotWidth / 2 + 4,
      120,
    );
    final outwardPoint = Vector2(
      PhaseRailLayout.centerX + PhaseRailLayout.pillWidth / 2 + 20,
      PhaseRailLayout.centerY + PhaseRailLayout.pillCenterY(3),
    );

    expect(
      game.world.componentsAtPoint(adjacentBoardPoint),
      isNot(contains(rail)),
    );
    expect(game.world.componentsAtPoint(outwardPoint), contains(rail));
  });

  testWidgets(
    'GameWidget routes directional rail hits without stealing board taps',
    (tester) async {
      var phaseTaps = 0;
      var surrenderTaps = 0;
      var enabled = true;
      final game = DuelFieldGame(listenProviders: false);
      final taps = <int>[];
      game.onPhaseTap = (index) {
        taps.add(index);
        phaseTaps++;
      };
      game.isPhaseEnabled = (i) => enabled && i >= 3;
      game.onSurrenderTap = () => surrenderTaps++;
      game.isSurrenderEnabled = () => enabled;
      await tester.pumpWidget(_gameHost(game, size: const Size(800, 600)));
      await tester.pump();
      await tester.pump();
      game.camera.viewfinder.zoom = 0.4;
      final rail = game.phaseRailComponent;
      rail.notifyStateChanged();

      final boardPoint = Vector2(
        290,
        PhaseRailLayout.centerY + PhaseRailLayout.pillCenterY(3),
      );
      final probe = _TapProbe(boardPoint);
      game.world.add(probe);
      await tester.pump();
      expect(probe.isMounted, isTrue);

      Offset screenPoint(double x, double y) =>
          game.worldToWidget(Vector2(x, y));

      await tester.tapAt(screenPoint(boardPoint.x, boardPoint.y));
      await tester.pump(const Duration(milliseconds: 50));
      expect(probe.taps, 1);
      expect(phaseTaps, 0);
      expect(surrenderTaps, 0);

      const outwardX =
          PhaseRailLayout.centerX + PhaseRailLayout.pillWidth / 2 + 20;
      await tester.tapAt(
        screenPoint(
          outwardX,
          PhaseRailLayout.centerY + PhaseRailLayout.pillCenterY(3),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(phaseTaps, 1);
      expect(surrenderTaps, 0);
      expect(probe.taps, 1);

      await tester.tapAt(
        screenPoint(
          outwardX,
          PhaseRailLayout.centerY + PhaseRailLayout.surrenderButtonCenterY,
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(phaseTaps, 1);
      expect(surrenderTaps, 1);

      for (final i in [2, 4, 5]) {
        await tester.tapAt(
          screenPoint(
            PhaseRailLayout.centerX,
            PhaseRailLayout.centerY + PhaseRailLayout.pillCenterY(i),
          ),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(taps, [3, 4, 5]);
      enabled = false;
      rail.notifyStateChanged();
      await tester.tapAt(
        screenPoint(
          outwardX,
          PhaseRailLayout.centerY + PhaseRailLayout.pillCenterY(3),
        ),
      );
      await tester.tapAt(
        screenPoint(
          outwardX,
          PhaseRailLayout.centerY + PhaseRailLayout.surrenderButtonCenterY,
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(phaseTaps, 3);
      expect(surrenderTaps, 1);
      expect(probe.taps, 1);
    },
  );
}
