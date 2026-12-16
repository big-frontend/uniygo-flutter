/// 卡组顶公开（MSG_DECK_TOP / TAG_SWAP 的 topCode）与卡组翻开展示
/// （MSG_REVERSE_DECK）的归属测试。
///
/// 这两条消息都是「把卡披露给玩家看」：状态与战报归确认层
/// （cardConfirmProvider）；board 不再持有卡组顶字段。
library;

import 'package:biz/duel/field/card_confirm_provider.dart';
import 'package:biz/duel/field/duel_log_provider.dart';
import 'package:biz/duel/states/card_confirm_state.dart';
import 'package:duelink/duelink.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProviderContainer container;

  setUp(() => container = ProviderContainer());
  tearDown(() => container.dispose());

  CardConfirmNotifier notifier() =>
      container.read(cardConfirmProvider.notifier);
  CardConfirmState read() => container.read(cardConfirmProvider);

  group('卡组顶公开', () {
    test('按引擎玩家号存两侧卡组顶，互不覆盖', () {
      // handleDeckTop 需要卡库解析卡名（router 侧有桩），这里直接验状态入口。
      notifier().setDeckTop(player: 0, code: 444, isReversed: true);
      notifier().setDeckTop(player: 1, code: 555);
      expect(read().deckTops[0]?.code, 444);
      expect(read().deckTops[0]?.isReversed, isTrue);
      expect(read().deckTops[1]?.code, 555);
      expect(read().deckTops[1]?.isReversed, isFalse);
    });

    test('code<=0（未知/失效）→ 清掉该玩家', () {
      notifier().setDeckTop(player: 0, code: 444);
      expect(read().deckTops[0], isNotNull);
      notifier().setDeckTop(player: 0, code: 0);
      expect(read().deckTops[0], isNull);
    });

    test('handleDeckTop 同步推进确认层翻开动效 tick 与触发方', () {
      notifier().handleDeckTop(
        const MsgDeckTop(player: 1, sequence: 0, code: 444, isReversed: true),
      );
      expect(read().deckTops[1]?.code, 444);
      expect(read().deckTopRevealPlayer, 1);
      expect(read().deckTopRevealTick, 1);
    });

    test('clearDeckTopFor 只清指定玩家；clearDeckTops 清全部', () {
      notifier().setDeckTop(player: 0, code: 1);
      notifier().setDeckTop(player: 1, code: 2);

      notifier().clearDeckTopFor(0);
      expect(read().deckTops[0], isNull);
      expect(read().deckTops[1], isNotNull);

      notifier().clearDeckTops();
      expect(read().deckTops, isEmpty);
    });
  });

  group('卡组翻开展示', () {
    test('记录翻开方与卡密（战报由 router 落盘，本层不写）', () {
      notifier().handleReverseDeck(
        const MsgReverseDeck(player: 1, count: 2, cards: [11, 22]),
      );
      expect(read().revealedDeckPlayer, 1);
      expect(read().revealedDeckCards, const [11, 22]);
      expect(read().reverseDeckPlayer, 1);
      expect(read().reverseDeckTick, 1);
      expect(container.read(duelLogProvider).logs, isEmpty);
    });

    test('新对局（resetForNewDuel）清掉卡组顶与翻牌内容', () {
      notifier().setDeckTop(player: 0, code: 1);
      notifier().handleReverseDeck(
        const MsgReverseDeck(player: 0, count: 1, cards: [7]),
      );
      notifier().resetForNewDuel();
      expect(read().deckTops, isEmpty);
      expect(read().revealedDeckPlayer, isNull);
      expect(read().revealedDeckCards, isEmpty);
    });
  });
}
