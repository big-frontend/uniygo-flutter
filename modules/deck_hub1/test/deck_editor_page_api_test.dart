import 'package:deck_hub1/deck_hub.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('createDeckEditorPage 透传 args，createDeckHubPage 返回卡组中心', () {
    final page = createDeckEditorPage({
      'initialDeckName': '青眼白龙',
      'noCheckDeck': true,
      'lfTableHash': 123,
      'lockDeckSelection': true,
      'lockDeckName': true,
    });
    expect(page, isA<DeckEditorPage>());
    expect(page.args?['initialDeckName'], '青眼白龙');
    expect(page.args?['noCheckDeck'], isTrue);
    expect(page.args?['lfTableHash'], 123);
    expect(page.args?['lockDeckSelection'], isTrue);
    expect(page.args?['lockDeckName'], isTrue);
    expect(createDeckHubPage(null), isA<DeckHubPage>());
  });

  test('DeckEditorPage 出参与旧编辑器通用 Map 契约一致', () {
    expect(buildDeckEditorSaveResult(saved: true), {
      'saved': true,
      'validationErrors': null,
    });
    expect(
      buildDeckEditorSaveResult(
        saved: true,
        validationErrors: const ['主卡组不足 40 张'],
      ),
      {
        'saved': true,
        'validationErrors': ['主卡组不足 40 张'],
      },
    );
    expect(buildDeckEditorSaveResult(saved: false), {
      'saved': false,
      'validationErrors': null,
    });
  });
}
