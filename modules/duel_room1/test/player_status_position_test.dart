import 'package:duel_room1/field/duel_field_game.dart';
import 'package:flame/components.dart';
import 'package:flame_riverpod/flame_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final viewport in [
    const Size(1280, 700),
    const Size(844, 390),
    const Size(667, 320),
  ]) {
    testWidgets('LP 面板位于场地左下/右上预留区，不占卡槽（$viewport）', (tester) async {
      await tester.binding.setSurfaceSize(viewport);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final game = DuelFieldGame(listenProviders: false);
      await tester.pumpWidget(
        ProviderScope(
          child: RiverpodAwareGameWidget<DuelFieldGame>(
            key: GlobalKey<RiverpodAwareGameWidgetState<DuelFieldGame>>(),
            game: game,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      game.setHandBarsVisible(true);
      await tester.pump(const Duration(milliseconds: 50));
      final topLeft = game.worldToWidget(Vector2(-294, -258));
      final bottomRight = game.worldToWidget(Vector2(294, 258));
      final board = Rect.fromPoints(topLeft, bottomRight);
      final self = game.selfStatusComponent.toRect();
      final opp = game.oppStatusComponent.toRect();
      expect(self.top, greaterThan(board.bottom));
      expect(opp.bottom, lessThan(board.top));
      final outer = DuelFieldLayout.lastColX + DuelFieldLayout.slotWidth / 2;
      expect(
        self.right,
        closeTo(game.worldToWidget(Vector2(-outer, 0)).dx, 0.01),
      );
      expect(opp.left, closeTo(game.worldToWidget(Vector2(outer, 0)).dx, 0.01));
      final margin = 8 * (viewport.height / 1080);
      expect(self.bottom, lessThanOrEqualTo(game.safeRect.bottom - margin + 1e-6));
      expect(opp.top, greaterThanOrEqualTo(game.safeRect.top + margin - 1e-6));
      expect(self.width, closeTo(opp.width, 1e-4));
      expect(self.height, closeTo(opp.height, 1e-4));
      expect(self.height, lessThanOrEqualTo(74));
    });
  }
}
