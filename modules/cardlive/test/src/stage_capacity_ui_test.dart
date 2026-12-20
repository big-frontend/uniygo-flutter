import 'package:cardlive/src/card_live_page.dart';
import 'package:cardlive/src/monster_catalog.dart';
import 'package:cardlive/src/stage/stage_controller.dart';
import 'package:cardlive/src/stage/stage_venue_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('卡库添加与预览均提示满员，不会多出怪兽', (tester) async {
    tester.view.physicalSize = const Size(1300, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    late StageController stage;
    await tester.pumpWidget(
      MaterialApp(
        home: CardLivePage(
          stageBuilder: (_, controller) {
            stage = controller;
            return const SizedBox();
          },
        ),
      ),
    );
    for (var i = 0; i < StageVenueLayout.capacity; i++) {
      stage.add(
        LiveMonster(
          id: 'full-$i',
          code: 9000000 + i,
          name: 'Full $i',
          description: '',
          accent: Colors.cyan,
        ),
      );
    }
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('cardlive-add-cyber-dragon')));
    await tester.pumpAndSettle();
    expect(find.text(StageVenueLayout.fullMessage), findsOneWidget);
    expect(stage.actors, hasLength(StageVenueLayout.capacity));
    await tester.tap(
      find.byKey(const ValueKey('cardlive-monster-cyber-dragon')),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text(StageVenueLayout.fullMessage),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('cardlive-preview-add')));
    await tester.pumpAndSettle();
    expect(stage.actors, hasLength(StageVenueLayout.capacity));
  });
}
