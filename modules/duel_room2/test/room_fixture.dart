import 'package:biz/service_providers.dart';
import 'package:biz/ygo_data_service.dart';
import 'package:resource_data/ygo_data.dart';

class RoomTestSettings extends YgoSettingsNotifier {
  @override
  YgoSettingsState build() => const YgoSettingsState(
    recordDuels: false,
    autoMonsterPosition: false,
    autoSpellTrapPosition: false,
  );
}

class RoomTestData implements YgoDataService {
  final DeckInfo deck;
  RoomTestData([DeckInfo? fixture])
    : deck =
          fixture ??
          DeckInfo(
            deckName: '赛道测试',
            mainDeck: const [DeckCard(code: 101)],
            sideDeck: const [DeckCard(code: 102)],
          );
  @override
  Future<List<DeckInfo>> loadDeckList() async => [deck];
  @override
  Future<DeckInfo?> loadDeck(String deckKey) async => deck;
  @override
  CardInfo getCardCached(int code) =>
      CardInfo(code: code, type: 1, name: '骑手 $code', desc: '测试卡片');
  @override
  Future<CardInfo?> getCard(int code) async => getCardCached(code);
  @override
  LfTable? getLfTable(int code) => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
