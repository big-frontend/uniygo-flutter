/// 同卡重复特召动作去重测试。
///
/// 引擎（ocgcore）生成 MSG_SELECT_IDLECMD 的特召列表时按「效果」枚举、却用
/// 整卡级 is_special_summonable 判定：一张卡注册了多个特召手续（如坏兽
/// 「到对方场上」/「到自己场上」）时，只要任意一个手续条件成立，同一张卡会按
/// 手续数重复出现在下发列表里。这些重复条目选中后行为完全等价（response 只
/// 定位到卡，引擎随后会重新筛真正可用的手续），菜单必须只保留一条。
library;

import 'dart:typed_data';

import 'package:biz/duel/field/action_menu_provider.dart';
import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/duel/field/select_provider.dart';
import 'package:biz/duel/states/playmat_resolved_action.dart';
import 'package:biz/duel/states/select/select_prompt.dart';
import 'package:biz/duel/states/select_state.dart';
import 'package:biz/service_providers.dart';
import 'package:biz/util/action_resolve.dart';
import 'package:biz/ygo_data_service.dart';
import 'package:biz/ygo_sound_service.dart';
import 'package:duelink/duelink.dart' hide CardInfo;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resource_data/ygo_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubCardService extends ICardService {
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

class _StubDeckService extends IDeckService {
  @override
  Future<List<DeckInfo>> loadDeckList() async => const [];
}

class _StubBanlistService extends IBanlistService {
  @override
  LfTable? getLfTable(int hash) => null;
}

/// 手牌快照（player 与 controller 一致；board 默认 myController=0）。
Uint8List handSnapshot(int player, List<(int code, int seq)> cards) {
  final msg = MsgUpdateData(
    player: player,
    zone: CARD_ZONE_HAND,
    actions: [
      for (final (code, seq) in cards)
        MsgUpdateAction(
          flag: 0x3,
          code: code,
          location: CardLocation(
            controller: player,
            location: CARD_ZONE_HAND,
            sequence: seq,
            position: POS_FACEUP_ATTACK,
          ),
        ),
    ],
    rawData: Uint8List(0),
  );
  return msg.encode();
}

void main() {
  PlaymatResolvedAction sp(int response) => PlaymatResolvedAction(
        label: '特殊召唤',
        response: response,
        kind: PlaymatResolvedActionKind.specialSummon,
        code: 63941210,
        controller: 0,
        location: CARD_ZONE_HAND,
        sequence: 0,
      );

  group('deduplicateSpecialSummons（纯函数）', () {
    test('同卡重复特召只保留第一条', () {
      final result = deduplicateSpecialSummons([sp(0x10000), sp(0x10001)]);
      expect(result, hasLength(1));
      expect(result.single.response, 0x10000);
    });

    test('不同位置/卡号的特召不去重', () {
      final other = PlaymatResolvedAction(
        label: '特殊召唤',
        response: 0x10001,
        kind: PlaymatResolvedActionKind.specialSummon,
        code: 55063751,
        controller: 0,
        location: CARD_ZONE_HAND,
        sequence: 1,
      );
      final result = deduplicateSpecialSummons([sp(0x10000), other]);
      expect(result, hasLength(2));
    });

    test('非特召动作不受影响', () {
      const activate = PlaymatResolvedAction(
        label: '发动',
        response: 0x50000,
        kind: PlaymatResolvedActionKind.activate,
      );
      final result = deduplicateSpecialSummons([sp(0x10000), activate, sp(0x10001)]);
      expect(result.map((a) => a.kind), [
        PlaymatResolvedActionKind.specialSummon,
        PlaymatResolvedActionKind.activate,
      ]);
    });
  });

  group('手牌菜单（provider 级回归）', () {
    TestWidgetsFlutterBinding.ensureInitialized();

    late ProviderContainer container;
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      container = ProviderContainer(
        overrides: [
          dataServiceProvider.overrideWithValue(
            YgoDataService(
              cardService: _StubCardService(),
              deckService: _StubDeckService(),
              banlistService: _StubBanlistService(),
            ),
          ),
          ygoSoundServiceProvider.overrideWithValue(YgoSoundService()),
        ],
      );
    });
    tearDown(() => container.dispose());

    test('坏兽在手牌下发两条特召时，菜单只显示一条', () {
      // 坏星坏兽 席兹奇埃鲁（63941210）在手牌 seq=0；
      // 引擎按两个特召手续重复下发同一张卡（response 不同、卡相同）。
      container
          .read(duelBoardProvider.notifier)
          .applyUpdateData(
            MsgUpdateData.decode(handSnapshot(0, [(63941210, 0)])),
          );
      container.read(selectProvider.notifier).state = const SelectState(
        currentSelect: IdleCmdPrompt(),
        selectedIdleActions: [
          IdleAction(
            type: IdleCmdType.spSummon,
            sequence: 0x10000,
            code: 63941210,
            controller: 0,
            location: CARD_ZONE_HAND,
            locationSequence: 0,
            position: POS_FACEUP_ATTACK,
          ),
          IdleAction(
            type: IdleCmdType.spSummon,
            sequence: 0x10001,
            code: 63941210,
            controller: 0,
            location: CARD_ZONE_HAND,
            locationSequence: 0,
            position: POS_FACEUP_ATTACK,
          ),
        ],
      );

      container.read(actionMenuProvider.notifier).openHand(0);
      final entries = container.read(handActionMenuProvider);

      expect(entries, hasLength(1), reason: '同卡重复特召条目应被去重');
      expect(entries.single.label, '特殊召唤');
    });
  });
}
