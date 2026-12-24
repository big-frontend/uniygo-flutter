import 'package:biz/duel/states/field_card.dart';
import 'package:duel_room1/field/duel_field_game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:duel_room1/widgets/pointer_feedback.dart';

void main() {
  group('DuelFieldGame 右键回调透传', () {
    test('构造参数正确保留', () {
      FieldCard? capturedCard;
      int? capturedFieldCode;
      int? capturedHandIndex;
      int? capturedHandCode;

      final game = DuelFieldGame(
        listenProviders: false,
        contextMenuEnabled: true,
      )
        ..onFieldCardSecondaryTap = (card, code) {
          capturedCard = card;
          capturedFieldCode = code;
        }
        ..onHandCardSecondaryTap = (index, code) {
          capturedHandIndex = index;
          capturedHandCode = code;
        };

      expect(game.contextMenuEnabled, isTrue);

      const card = FieldCard(
        code: 12345,
        controller: 0,
        zone: 4,
        sequence: 0,
        position: 0x1,
      );
      game.onFieldCardSecondaryTap?.call(card, card.code);
      expect(capturedCard, card);
      expect(capturedFieldCode, 12345);

      game.onHandCardSecondaryTap?.call(2, 67890);
      expect(capturedHandIndex, 2);
      expect(capturedHandCode, 67890);
    });

    test('默认不启用上下文菜单', () {
      final game = DuelFieldGame(listenProviders: false);
      expect(game.contextMenuEnabled, isFalse);
      expect(game.onFieldCardSecondaryTap, isNull);
      expect(game.onHandCardSecondaryTap, isNull);
    });
  });

  group('ClickableCursor / HoverHighlight', () {
    testWidgets('包裹可点击 MouseRegion 与悬停高亮', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: ClickableCursor(
            child: HoverHighlight(child: SizedBox(width: 100, height: 100)),
          ),
        ),
      );

      final clickableRegion = find.descendant(
        of: find.byType(ClickableCursor),
        matching: find.byWidgetPredicate(
          (w) => w is MouseRegion && w.cursor == SystemMouseCursors.click,
        ),
      );
      expect(clickableRegion, findsOneWidget);
    });

  });
}
