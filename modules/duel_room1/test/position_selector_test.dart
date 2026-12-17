import 'package:biz/duel/states/select/select_prompt.dart';
import 'package:duel_room1/field/widgets/card/card_widget.dart';
import 'package:duel_room1/field/widgets/selector/position_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('表示形式弹窗的守备预览按 90° 横放且不会缩成小图', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 520,
              height: 300,
              child: PositionSelector(
                select: const PositionPrompt(
                  options: [
                    SelectOption(code: 0, position: 0x1, label: '表侧攻击'),
                    SelectOption(code: 0, position: 0x4, label: '表侧守备'),
                  ],
                ),
                onSelect: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final cards = find.byType(CardWidget);
    expect(cards, findsNWidgets(2));
    final rotated = find.byType(RotatedBox);
    expect(rotated, findsOneWidget);
    expect(tester.widget<RotatedBox>(rotated).quarterTurns, 1);

    final attackRect = tester.getRect(cards.first);
    final defenseRect = tester.getRect(cards.last);
    // 守备预览视觉宽高比约 132:92（横放），且与攻击预览面积同量级，
    // 不再出现原实现 0.74 二次缩放后缩成小图的问题。
    expect(defenseRect.width, greaterThan(defenseRect.height));
    expect(
      defenseRect.width / defenseRect.height,
      closeTo(132 / 92, 0.08),
    );
    expect(
      defenseRect.width * defenseRect.height,
      greaterThan(attackRect.width * attackRect.height * 0.4),
    );
    expect(tester.takeException(), isNull);
  });
}
