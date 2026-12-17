import 'package:biz/duel/states/playmat_anchor_data.dart';
import 'package:duel_room1/field/duel_field_game.dart';
import 'package:flame_riverpod/flame_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('首帧前设置手牌栏可见性并在装配时上报锚点，不触发 LateInitializationError', (
    tester,
  ) async {
    final game = DuelFieldGame(listenProviders: false);
    game.setHandBarsVisible(true);
    PlaymatAnchorData? reported;
    game.onAnchorsChanged = (data) => reported = data;

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: RiverpodAwareGameWidget<DuelFieldGame>(
            key: GlobalKey<RiverpodAwareGameWidgetState<DuelFieldGame>>(),
            game: game,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(tester.takeException(), isNull);
    expect(game.handBarsVisible, isTrue);
    expect(reported, isNotNull);
  });
}
