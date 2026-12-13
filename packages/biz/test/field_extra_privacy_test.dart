/// 额外卡组可见性：我方卡码完整下发，**对方只下发隐藏段（仅张数）**。
///
/// 服务端对「对方 EXTRA」的 MSG_UPDATE_DATA 是 15 条「全零 payload 的隐藏段」
///（single_duel.cpp 的 hidden_segments memset）：解码层以前把这些段整条丢掉，
/// 于是连张数都丢了，区域浏览器显示（空）——看起来像客户端不支持查看。
/// 现在解码层对任何区域都按槽位序号补一条未知占位，张数得以保留。
library;

import 'dart:typed_data';

import 'package:biz/duel/field/duel_board_provider.dart';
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

/// 服务端「隐藏卡」的真实线格式：[slots] 条 80 字节记录，payload 全零。
Uint8List hiddenExtraSnapshot(int player, {int slots = 15}) {
  final bytes = <int>[player, CARD_ZONE_EXTRA];
  for (var i = 0; i < slots; i++) {
    // int32 长度 = 80（小端），随后 76 字节零 payload。
    bytes.addAll(const [80, 0, 0, 0]);
    bytes.addAll(List<int>.filled(76, 0));
  }
  return Uint8List.fromList(bytes);
}

/// 正常快照（带卡码）：走 encode 路径。
Uint8List visibleExtraSnapshot(int player, List<int> codes) {
  final msg = MsgUpdateData(
    player: player,
    zone: CARD_ZONE_EXTRA,
    actions: [
      for (var i = 0; i < codes.length; i++)
        MsgUpdateAction(
          flag: 0x3,
          code: codes[i],
          location: CardLocation(
            controller: player,
            location: CARD_ZONE_EXTRA,
            sequence: i,
            position: 0,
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

  void apply(Uint8List bytes) => container
      .read(duelBoardProvider.notifier)
      .applyUpdateData(MsgUpdateData.decode(bytes));

  test('解码隐藏段：15 条记录 → 15 条未知占位（张数不再丢）', () {
    final msg = MsgUpdateData.decode(hiddenExtraSnapshot(1));
    expect(msg.actions.length, 15);
    for (var i = 0; i < msg.actions.length; i++) {
      final action = msg.actions[i];
      expect(action.code, isNull, reason: '隐藏段的卡码不可知');
      expect(action.location!.controller, 1);
      expect(action.location!.location, CARD_ZONE_EXTRA);
      expect(action.location!.sequence, i);
    }
  });

  test('对方额外卡组：只剩张数占位（区域浏览器显示「共 15 张」）', () {
    apply(hiddenExtraSnapshot(1));
    final board = container.read(duelBoardProvider);
    final codes = board.getZoneCodes('opp_extra');
    expect(codes.length, 15, reason: '张数要能数出来');
    expect(codes.every((code) => code == 0), isTrue, reason: '协议不下发对手卡码');
    expect(board.topZoneCode('opp_extra'), 0);
  });

  test('我方额外卡组：卡码完整落到 self_extra', () {
    apply(visibleExtraSnapshot(0, [41739381, 29301450]));
    final board = container.read(duelBoardProvider);
    expect(board.getZoneCodes('self_extra'), [41739381, 29301450]);
  });

  test('对方额外卡组被公开（带卡码）时照常可读', () {
    apply(visibleExtraSnapshot(1, [46724542]));
    final board = container.read(duelBoardProvider);
    expect(board.getZoneCodes('opp_extra'), [46724542]);
  });
}
