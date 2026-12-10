/// 怪兽区整区快照必须**一次提交**：中间「整区为空」的帧一旦下发，
/// 3D 立牌会把整排怪拆掉再重建（实机=召唤/发动效果时整排闪一下）。
library;

import 'dart:typed_data';

import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/duel/states/duel_board_state.dart';
import 'package:biz/service_providers.dart';
import 'package:biz/ygo_data_service.dart';
import 'package:biz/ygo_sound_service.dart';
import 'package:duelink/duelink.dart' hide CardInfo;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resource_data/ygo_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Card extends ICardService {
  @override
  dynamic envType;
  @override
  Future<CardInfo?> getCard(int code) async => null;
  @override
  Future<Uint8List> getCardImage(int code) => throw UnimplementedError();
  @override
  String getCardImageUrl(int code) => '';
  @override
  Future<List<CardInfo>> searchCards(String keyword) async => const [];
  @override
  Future<List<CardInfo>> searchCombined({
    String? query,
    int? cardType,
    int? attribute,
    int? race,
    int maxResults = 100,
  }) async => const [];
}

class _Deck extends IDeckService {
  @override
  Future<List<DeckInfo>> loadDeckList() async => const [];
}

class _Banlist extends IBanlistService {
  @override
  LfTable? getLfTable(int hash) => null;
}

class _Duel implements IDuelService {
  @override
  Stream<RoomStage> get onRoomStageChange => const Stream.empty();
  @override
  Stream<YgoStocMsg> get onServerMessage => const Stream.empty();
  @override
  Stream<YgoStocMsg> get onChatServerMessage => const Stream.empty();
  @override
  Stream<DuelPhase> get onDuelPhaseMessage => const Stream.empty();
  @override
  ConnectionState get connectionState => ConnectionConnected();
  @override
  Future<void> connect(Uri address) async {}
  @override
  Future<void> disconnect() async {}
  @override
  void setPlayerName(String name) {}
  @override
  void enterRoom(String password) {}
  @override
  void submitDeck(
    Uint8List mainDeck,
    Uint8List extraDeck, [
    Uint8List? sideDeck,
  ]) {}
  @override
  void ready() {}
  @override
  void unready() {}
  @override
  void startDuel() {}
  @override
  void kickPlayer(int pos) {}
  @override
  void becomeObserver() {}
  @override
  void becomeDuelist() {}
  @override
  void chooseHand(HandType hand) {}
  @override
  void chooseTurnOrder(bool goFirst) {}
  @override
  void playGameResponse(CtosGameMsgResponse response) {}
  @override
  void surrender() {}
  @override
  void confirmTime() {}
  @override
  void sendChat(String message) {}
}

/// 组一条区域快照线数据（flag=0x3：code+position，与服务器实测一致）。
Uint8List zoneSnapshot(
  int player,
  int zone,
  List<(int code, int seq, int pos)> cards,
) {
  final msg = MsgUpdateData(
    player: player,
    zone: zone,
    actions: [
      for (final (code, seq, pos) in cards)
        MsgUpdateAction(
          flag: 0x3,
          code: code,
          location: CardLocation(
            controller: player,
            location: zone,
            sequence: seq,
            position: pos,
          ),
        ),
    ],
    rawData: Uint8List(0),
  );
  return msg.encode();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProviderContainer container;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    container = ProviderContainer(
      overrides: [
        duelServiceProvider.overrideWithValue(_Duel()),
        dataServiceProvider.overrideWithValue(
          YgoDataService(
            cardService: _Card(),
            deckService: _Deck(),
            banlistService: _Banlist(),
          ),
        ),
        ygoSoundServiceProvider.overrideWithValue(YgoSoundService()),
      ],
    );
  });
  tearDown(() => container.dispose());

  DuelBoardNotifier notifier() => container.read(duelBoardProvider.notifier);

  test('整区快照只通知一次，且不下发「整区为空」的中间帧', () {
    notifier().applyUpdateData(
      MsgUpdateData.decode(
        zoneSnapshot(1, CARD_ZONE_MZONE, [
          (70095154, 0, POS_FACEUP_ATTACK),
          (70095154, 2, POS_FACEUP_ATTACK),
        ]),
      ),
    );

    var notifications = 0;
    var sawEmptyMiddleFrame = false;
    final sub = container.listen<DuelBoardState>(duelBoardProvider, (_, next) {
      notifications++;
      final hasMonster = next.fieldCards.keys.any(
        (key) => key.startsWith('1_4_'),
      );
      if (!hasMonster) sawEmptyMiddleFrame = true;
    });

    notifier().applyUpdateData(
      MsgUpdateData.decode(
        zoneSnapshot(1, CARD_ZONE_MZONE, [
          (70095154, 0, POS_FACEUP_ATTACK),
          (70095154, 1, POS_FACEUP_ATTACK),
          (70095154, 2, POS_FACEUP_ATTACK),
        ]),
      ),
    );
    sub.close();

    expect(notifications, 1, reason: '整区重建必须一次性提交');
    expect(sawEmptyMiddleFrame, isFalse, reason: '不能下发整区为空的中间态');
    expect(container.read(duelBoardProvider).fieldCards.keys.toSet(), {
      '1_4_0',
      '1_4_1',
      '1_4_2',
    });
  });

  test('整区快照不影响其它区域（后场卡保留）', () {
    notifier().applyUpdateData(
      MsgUpdateData.decode(
        zoneSnapshot(1, CARD_ZONE_SZONE, [(40605147, 2, POS_FACEUP_ATTACK)]),
      ),
    );
    notifier().applyUpdateData(
      MsgUpdateData.decode(
        zoneSnapshot(1, CARD_ZONE_MZONE, [(70095154, 0, POS_FACEUP_ATTACK)]),
      ),
    );

    final keys = container.read(duelBoardProvider).fieldCards.keys.toSet();
    expect(keys, {'1_8_2', '1_4_0'});
  });
}
