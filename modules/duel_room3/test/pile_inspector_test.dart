import 'package:biz/duel/states/duel_menu.dart';
import 'package:duel_room3/field/widgets/inspector/multi_card_inspector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('牌堆标题包含未公开卡，列表只展示公开条目', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MultiCardInspector(
            zoneKey: 'self_removed',
            entries: const [MultiCardEntry(sequence: 0, code: 123)],
            actions: const [],
            activatableSequences: const {},
            selectedSequence: null,
            recordedCount: 3,
            isDuelist: true,
            onCardTap: (_) {},
            onClose: () {},
          ),
        ),
      ),
    );
    expect(find.text('(3)'), findsOneWidget);
    expect(find.text('另有 2 张未公开卡片'), findsOneWidget);
  });
}
