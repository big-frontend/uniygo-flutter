import 'package:deck_editor3/src/my_decks/deck_editor_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('deck editor uses the Ardot 844x390 three-column geometry', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(844, 390));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const MaterialApp(
        home: SizedBox(
          width: 844,
          height: 390,
          child: DeckEditorCanvasLayout(
            header: SizedBox.expand(),
            pool: SizedBox.expand(),
            deck: SizedBox.expand(),
            detail: SizedBox.expand(),
          ),
        ),
      ),
    );

    final header = find.byKey(const Key('deck-editor-header'));
    final pool = find.byKey(const Key('deck-editor-pool'));
    final deck = find.byKey(const Key('deck-editor-deck'));
    final detail = find.byKey(const Key('deck-editor-detail'));

    expect(tester.getTopLeft(header), Offset.zero);
    expect(tester.getSize(header), const Size(844, 45));
    expect(tester.getTopLeft(pool), const Offset(16, 56));
    expect(tester.getSize(pool), const Size(300, 318));
    expect(tester.getTopLeft(deck), const Offset(328, 56));
    expect(tester.getSize(deck), const Size(306, 318));
    expect(tester.getTopLeft(detail), const Offset(646, 56));
    expect(tester.getSize(detail), const Size(182, 318));

    expect(tester.getTopLeft(deck).dx - tester.getTopRight(pool).dx, 12);
    expect(tester.getTopLeft(detail).dx - tester.getTopRight(deck).dx, 12);
  });
}
