/// 通过宿主公开入口验证卡组中心、编辑器和等待室会话。
library;

import 'package:biz/service_loader.registrations.g.dart';
import 'package:deck_hub1/deck_hub.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(registerAllServices);

  testWidgets('独立卡组中心切换市场、返回本地并新建', (tester) async {
    var created = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: DeckHubPage(
          myDecksPage: const Text('本地列表'),
          marketPage: const Text('市场列表'),
          onNewDeck: () => created++,
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('deck-market-tab')));
    await tester.pumpAndSettle();
    expect(find.text('市场列表'), findsOneWidget);
    expect(find.byKey(const Key('new-deck-button')), findsNothing);
    await tester.tap(find.byKey(const Key('my-decks-tab')));
    await tester.pumpAndSettle();
    expect(find.text('本地列表'), findsOneWidget);
    await tester.tap(find.byKey(const Key('new-deck-button')));
    expect(created, 1);
  });

  testWidgets('等待室锁定名称，切换分区并返回宿主', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<Object?>(
                    builder: (_) => createDeckEditorPage({
                      'noCheckDeck': true,
                      'lockDeckName': true,
                      'lockDeckSelection': true,
                    }),
                  ),
                ),
                child: const Text('组卡'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('组卡'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final field = find.descendant(
      of: find.byKey(const Key('deck-editor-header')),
      matching: find.byType(TextField),
    );
    expect(tester.widget<TextField>(field).readOnly, isTrue);
    final tab = find.byKey(const Key('editor-pane-1'));
    if (tab.evaluate().isNotEmpty) {
      await tester.tap(tab);
      await tester.pump();
    }
    for (final zone in ['extra', 'side', 'main']) {
      await tester.tap(find.byKey(Key('deck-editor-zone-$zone')));
      await tester.pump();
      expect(find.byKey(const Key('deck-editor-validation')), findsOneWidget);
    }
    await tester.tap(find.byKey(const Key('deck-editor-back')));
    await tester.pumpAndSettle();
    expect(find.text('组卡'), findsOneWidget);
  });
}
