/// 卡组持久化数据和等待室回传契约，均不需要网络。
library;

import 'package:deck_hub1/deck_hub.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resource_data/deck_info.dart';

void main() {
  test('卡表序列化保留各区数量和内置标记', () {
    final deck = DeckInfo(
      deckName: '卡组A',
      isBuiltin: true,
      mainDeck: const [DeckCard(code: 1, count: 2), DeckCard(code: 2)],
      extraDeck: const [DeckCard(code: 3, count: 3)],
      sideDeck: const [DeckCard(code: 4)],
    );
    final restored = DeckInfo.fromJson(deck.toJson());
    expect(restored.deckName, '卡组A');
    expect(restored.mainCount, 3);
    expect(restored.extraCount, 3);
    expect(restored.sideCount, 1);
    expect(restored.totalCount, 7);
    expect(restored.isBuiltin, isTrue);
    expect(restored.toJson(), deck.toJson());
  });

  test('从缺省字段恢复并复制，不改动原卡组', () {
    final original = DeckInfo.fromJson({'deckName': 'A'});
    expect(original.totalCount, 0);
    expect(original.isBuiltin, isFalse);
    final copy = original.copyWith(deckName: 'B');
    expect(copy.deckName, 'B');
    expect(original.deckName, 'A');
  });

  test('重复卡合并计数，不跨分区合并', () {
    final deck = DeckInfo.fromJson({
      'deckName': 'A',
      'main': [
        {'code': 7},
        {'code': 7},
      ],
      'side': [
        {'code': 7},
      ],
    });
    expect(deck.mainDeck.single.count, 2);
    expect(deck.sideDeck.single.count, 1);
  });

  test('等待室参数与保存结果透传', () {
    final args = {
      'noCheckDeck': false,
      'lfTableHash': 42,
      'lockDeckSelection': true,
      'lockDeckName': true,
      'initialDeckName': '卡组A',
    };
    expect(createDeckEditorPage(args).args, args);
    expect(buildDeckEditorSaveResult(saved: true, validationErrors: ['卡组未满']), {
      'saved': true,
      'validationErrors': ['卡组未满'],
    });
  });
}
