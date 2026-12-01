import 'package:duel_room1/loading/duel_field_loading_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('loading page finishes once after its handoff delay', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: DuelFieldLoadingPage(onFinished: () => calls++),
      ),
    );

    expect(find.text('正在载入决斗场地…'), findsOneWidget);
    expect(calls, 0);
    await tester.pump(const Duration(milliseconds: 699));
    expect(calls, 0);
    await tester.pump(const Duration(milliseconds: 1));
    expect(calls, 1);
    await tester.pump(const Duration(seconds: 1));
    expect(calls, 1);
  });

  testWidgets('disposing loading page cancels the handoff', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: DuelFieldLoadingPage(onFinished: () => calls++),
      ),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
    expect(calls, 0);
  });
}
