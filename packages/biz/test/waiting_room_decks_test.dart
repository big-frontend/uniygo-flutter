/// 等待房可选卡组：仅本地自建 + 云卡组；两者都没有时回退完整列表（内置）。
library;

import 'dart:typed_data';
import 'package:biz/util/deck_display_order.dart';

import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/service_providers.dart';
import 'package:biz/ygo_data_service.dart';
import 'package:duelink/duelink.dart' hide CardInfo;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resource_data/ygo_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Cards extends Fake implements ICardService {
  @override
  Future<CardInfo?> getCard(int code) async =>
      CardInfo(code: code, type: 0x11, name: 'card-$code');
}

class _Decks extends Fake implements IDeckService {
  _Decks(this.decks);
  final List<DeckInfo> decks;
  int localLoadCalls = 0;

  @override
  Future<List<DeckInfo>> loadDeckList() async => decks;

  @override
  Future<DeckInfo?> loadDeck(String key) async {
    localLoadCalls++;
    for (final d in decks) {
      if (d.deckName == key) return d;
    }
    return null;
  }
}

class _Banlist extends Fake implements IBanlistService {
  @override
  LfTable? getLfTable(int hash) => const LfTable();
}

class _Duel extends Fake implements IDuelService {
  @override
  void chooseHand(HandType hand) {}

  @override
  void submitDeck(Uint8List main, Uint8List extra, [Uint8List? side]) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<(ProviderContainer, _Decks)> setup(List<DeckInfo> decks) async {
    SharedPreferences.setMockInitialValues({});
    final deckService = _Decks(decks);
    final container = ProviderContainer(
      overrides: [
        duelServiceProvider.overrideWithValue(_Duel()),
        dataServiceProvider.overrideWithValue(
          YgoDataService(
            cardService: _Cards(),
            deckService: deckService,
            banlistService: _Banlist(),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container.read(duelRoomProvider.notifier).loadDecks();
    return (container, deckService);
  }

  test('排序保存后已打开的决斗房同步刷新并保留所选卡组', () async {
    final (container, _) = await setup([
      DeckInfo(deckName: 'A'),
      DeckInfo(deckName: 'B'),
    ]);
    final before = container.read(duelRoomProvider).selectedDeckName;
    await DeckDisplayOrder.save(['B', 'A']);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(
      container.read(duelRoomProvider).availableDecks.map((d) => d.deckName),
      ['B', 'A'],
    );
    expect(container.read(duelRoomProvider).selectedDeckName, before);
  });

  test('有本地自建卡组时等待房不展示内置卡组', () async {
    final (container, _) = await setup([
      DeckInfo(deckName: '本地卡组'),
      DeckInfo(deckName: '内置卡组', isBuiltin: true),
    ]);
    final names = container
        .read(duelRoomProvider)
        .availableDecks
        .map((d) => d.deckName)
        .toList();
    expect(names, ['本地卡组']);
    expect(container.read(duelRoomProvider).selectedDeckName, '本地卡组');
  });

  test('没有本地或云卡组时回退到内置卡组', () async {
    final (container, _) = await setup([
      DeckInfo(deckName: '内置卡组', isBuiltin: true),
    ]);
    final names = container
        .read(duelRoomProvider)
        .availableDecks
        .map((d) => d.deckName)
        .toList();
    expect(names, ['内置卡组']);
  });

  test('选中云卡组时直接使用云卡表，不查本地卡组', () async {
    final (container, deckService) = await setup(const []);
    final notifier = container.read(duelRoomProvider.notifier);
    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    notifier.state = notifier.state.copyWith(
      availableDecks: [
        DeckInfo(
          deckName: '云端白森',
          cloudDeckId: 'cloud-1',
          mainDeck: const [DeckCard(code: 100, count: 40)],
        ),
      ],
    );
    deckService.localLoadCalls = 0;
    final result = await notifier.selectDeck('云端白森');
    expect(result.error, isNull);
    expect(result.deck, isNotNull);
    expect(result.deck!.main, hasLength(40));
    expect(result.deck!.main.first.code, 100);
    expect(deckService.localLoadCalls, 0);
  });
}
