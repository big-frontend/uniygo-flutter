/// 手牌菜单的取数顺序回归测试。
///
/// handActionMenuProvider 的条目由「菜单锚点（actionMenuProvider 的
/// HandMenu）+ 当前选择窗口」派生：**必须先 openHand 再读**。曾经为了
/// 「空菜单也要提示」把读取提前到 openHand 之前，结果读到的永远是空表，
/// 表现就是「点击手牌不弹菜单」。
library;

import 'dart:typed_data';

import 'package:biz/duel/field/action_menu_provider.dart';
import 'package:biz/duel/field/inspector_provider.dart';
import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/duel/field/select_provider.dart';
import 'package:biz/duel/states/select/select_prompt.dart';
import 'package:biz/duel/states/select_state.dart';
import 'package:biz/service_providers.dart';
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

  void givenHandCardWithActivate() {
    container
        .read(duelBoardProvider.notifier)
        .applyUpdateData(
          MsgUpdateData.decode(handSnapshot(0, [(1142880, 0)])),
        );
    container.read(selectProvider.notifier).state = const SelectState(
      currentSelect: IdleCmdPrompt(),
      selectedIdleActions: [
        IdleAction(
          type: IdleCmdType.activate,
          sequence: 0x50000,
          code: 1142880,
          controller: 0,
          location: CARD_ZONE_HAND,
          locationSequence: 0,
          position: 0,
        ),
      ],
    );
  }

  test('openHand 之后才有条目（顺序不能反）', () {
    givenHandCardWithActivate();

    // 菜单还没打开：派生 provider 没有锚点，必须为空。
    expect(
      container.read(handActionMenuProvider),
      isEmpty,
      reason: '锚点未开时不应有条目——读到的空表正是「点了不弹菜单」的成因',
    );

    container.read(actionMenuProvider.notifier).openHand(0);
    final entries = container.read(handActionMenuProvider);
    expect(entries, isNotEmpty, reason: 'openHand 之后应能算出该手牌的动作');
    expect(entries.first.label, isNotEmpty);
  });

  test('没有可执行动作的手牌：菜单开着也没有条目', () {
    givenHandCardWithActivate();
    // 同一张手牌但窗口里没有该项（换成别的卡的下标）。
    container.read(actionMenuProvider.notifier).openHand(1);
    expect(container.read(handActionMenuProvider), isEmpty);
  });
  test('连锁就地选择期间检视公开卡不会被让位逻辑关闭', () {
    givenHandCardWithActivate();
    container.read(selectProvider.notifier).state = const SelectState(
      currentSelect: ChainPrompt(options: [SelectOption(code: 1142880, controller: 0, zone: CARD_ZONE_HAND, sequence: 0)], min: 0),
    );
    expect(container.read(selectPromptModeProvider), SelectPromptMode.inline);
    container.read(inspectorProvider.notifier).applyInspect(58069384, null);
    expect(container.read(needsHigherPriorityDismissProvider), isFalse);
    expect(container.read(inspectorProvider).showInspector, isTrue);
    container.read(actionMenuProvider.notifier).openHand(0);
    expect(container.read(needsHigherPriorityDismissProvider), isTrue);
  });

}
