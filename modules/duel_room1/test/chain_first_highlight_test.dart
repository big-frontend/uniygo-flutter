import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/duel/field/select_provider.dart';
import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/duel/states/duel_board_state.dart';
import 'package:biz/duel/states/duel_room_state.dart';
import 'package:biz/duel/states/select/select_prompt.dart';
import 'package:biz/duel/states/select_state.dart';
import 'package:duel_room1/field/components/card/card_component.dart';
import 'package:duel_room1/field/duel_field_game.dart';
import 'package:duel_room1/theme/duel_theme.dart';
import 'package:duelink/duelink.dart' show PlayerType;
import 'package:flame_riverpod/flame_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Board extends DuelBoardNotifier {
  @override
  DuelBoardState build() =>
      const DuelBoardState(mySeat: 0, selfHand: [101, 102]);
}

class _Room extends DuelRoomNotifier {
  @override
  DuelRoomState build() => const DuelRoomState(selfType: PlayerType.player1);
}

class _Select extends SelectNotifier {
  @override
  SelectState build() => const SelectState();
  void prompt(int? index) {
    state = SelectState(
      currentSelect: index == null
          ? null
          : ChainPrompt(
              min: 0,
              options: [
                SelectOption(
                  code: 101 + index,
                  controller: 0,
                  zone: 2,
                  sequence: index,
                ),
              ],
            ),
    );
  }
}

void main() {
  testWidgets('首次连锁、切换候选和取消立即更新手牌明暗', (tester) async {
    final select = _Select();
    final game = DuelFieldGame();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          duelRoomProvider.overrideWith(_Room.new),
          duelBoardProvider.overrideWith(_Board.new),
          selectProvider.overrideWith(() => select),
        ],
        child: RiverpodAwareGameWidget<DuelFieldGame>(
          key: GlobalKey<RiverpodAwareGameWidgetState<DuelFieldGame>>(),
          game: game,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    game.setHandBarsVisible(true);
    await tester.pump(const Duration(milliseconds: 50));
    final cards = game.handFanSelfComponent.children
        .whereType<CardComponent>()
        .toList();
    expect(cards, hasLength(2));
    for (final candidate in <int?>[1, 0, null]) {
      select.prompt(candidate);
      await tester.pump();
      for (var i = 0; i < 2; i++) {
        expect(cards[i].borderColor == DuelTheme.accent, i == candidate);
        expect(cards[i].dimmed, candidate != null && i != candidate);
      }
    }
  });
}
