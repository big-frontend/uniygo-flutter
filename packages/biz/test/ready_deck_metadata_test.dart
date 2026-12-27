import 'dart:typed_data';
import 'package:resource_data/env_config.dart';
import 'package:biz/widgets/room_banlist.dart';
import 'package:flutter/material.dart' hide Card;

import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/service_providers.dart';
import 'package:biz/ygo_data_service.dart';
import 'package:duelink/duelink.dart' hide CardInfo;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resource_data/ygo_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Cards extends Fake implements ICardService {
  _Cards(this.lookup);
  final Future<CardInfo?> Function(int) lookup;

  @override
  Future<CardInfo?> getCard(int code) => lookup(code);
}

class _Decks extends Fake implements IDeckService {
  _Decks(this.deck);
  final DeckInfo deck;

  @override
  Future<List<DeckInfo>> loadDeckList() async => [deck];

  @override
  Future<DeckInfo?> loadDeck(String key) async => deck;
}

class _Banlist extends Fake implements IBanlistService {
  @override
  LfTable? getLfTable(int hash) => const LfTable();
}

class _RetryBanlist extends Fake implements IBanlistService {
  int requests = 0;
  @override
  LfTable? getLfTable(int hash) {
    if (requests < 2) throw StateError('Banlist not loaded');
    return requests == 3 && hash == 42 ? const LfTable(name: '指定表') : null;
  }

  @override
  Future<Map<int, LfTable>> fetchBanlists(EnvConfig config) async {
    requests++;
    if (requests == 1) throw Exception('offline');
    if (requests == 2) return {1: const LfTable()};
    return {42: getLfTable(42)!};
  }
}

class _Duel extends Fake implements IDuelService {
  List<List<int>>? submitted;
  int readyCalls = 0;

  @override
  void submitDeck(Uint8List main, Uint8List extra, [Uint8List? side]) {
    List<int> codes(Uint8List bytes) {
      final data = ByteData.sublistView(bytes);
      return [
        for (var offset = 0; offset < bytes.length; offset += 4)
          data.getUint32(offset, Endian.little),
      ];
    }

    submitted = [codes(main), codes(extra), codes(side ?? Uint8List(0))];
  }

  @override
  void ready() => readyCalls++;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final deck = DeckInfo(
    deckName: 'sample',
    mainDeck: [
      const DeckCard(code: 100, count: 2),
      for (var code = 101; code < 139; code++) DeckCard(code: code),
    ],
    extraDeck: [for (var code = 200; code < 215; code++) DeckCard(code: code)],
    sideDeck: [for (var code = 300; code < 315; code++) DeckCard(code: code)],
  );

  Future<(_Duel, ProviderContainer)> setup(
    Future<CardInfo?> Function(int) lookup, {
    DeckInfo? selected,
    IBanlistService? banlist,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final service = _Duel();
    final container = ProviderContainer(
      overrides: [
        duelServiceProvider.overrideWithValue(service),
        dataServiceProvider.overrideWithValue(
          YgoDataService(
            cardService: _Cards(lookup),
            deckService: _Decks(selected ?? deck),
            banlistService: banlist ?? _Banlist(),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    final notifier = container.read(duelRoomProvider.notifier);
    await notifier.loadDecks();
    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    notifier.state = container
        .read(duelRoomProvider)
        .copyWith(roomOptions: const RoomOptions());
    return (service, container);
  }

  testWidgets('禁限表下载失败或缺少房间表可重试，成功后校验当前卡组但不准备', (tester) async {
    final banlist = _RetryBanlist();
    final (service, container) = await setup(
      (code) async => CardInfo(code: code, type: 0x11),
      banlist: banlist,
    );
    final notifier = container.read(duelRoomProvider.notifier);
    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    notifier.state = container
        .read(duelRoomProvider)
        .copyWith(roomOptions: const RoomOptions(lfTableHash: 42));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: RoomBanlist(
              hash: 42,
              builder: (table, status, retry) => TextButton(
                onPressed: retry,
                child: Text(table?.name ?? status ?? '无'),
              ),
            ),
          ),
        ),
      ),
    );
    for (final label in ['未加载', '下载失败', '未找到房间禁限表']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    expect(find.text('指定表'), findsOneWidget);
    expect(container.read(duelRoomProvider).invalidationDeckResult, isNotNull);
    expect(service.readyCalls, 0);
    expect(service.submitted, isNull);
  });

  for (final mode in ['missing', 'throws', 'partial']) {
    test('ready preserves every deck ID when metadata is $mode', () async {
      final (service, container) = await setup((code) async {
        if (mode == 'throws') throw StateError('database unavailable');
        if (mode == 'partial' && code.isEven) {
          return CardInfo(code: code, type: 0x11);
        }
        return null;
      });
      final error = await container
          .read(duelRoomProvider.notifier)
          .toggleReady();
      expect(error, isNull);
      expect(service.readyCalls, 1);
      expect(service.submitted, [
        [100, 100, for (var code = 101; code < 139; code++) code],
        [for (var code = 200; code < 215; code++) code],
        [for (var code = 300; code < 315; code++) code],
      ]);
      expect(container.read(duelRoomProvider).submittedDeck?.main.length, 40);
    });
  }

  test('ready still rejects a genuinely empty deck', () async {
    final (service, container) = await setup(
      (_) async => null,
      selected: DeckInfo(deckName: 'empty'),
    );
    expect(
      await container.read(duelRoomProvider.notifier).toggleReady(),
      '卡组为空或不存在',
    );
    expect(service.submitted, isNull);
    expect(service.readyCalls, 0);
  });

  test('ready retains local validation when metadata is available', () async {
    final (service, container) = await setup(
      (code) async => CardInfo(code: code, type: 0x11),
      selected: DeckInfo(
        deckName: 'too-small',
        mainDeck: const [DeckCard(code: 100)],
      ),
    );
    expect(
      await container.read(duelRoomProvider.notifier).toggleReady(),
      contains('主卡组不足40张'),
    );
    expect(service.submitted, isNull);
    expect(service.readyCalls, 0);
  });
}
