import 'dart:ffi' show DynamicLibrary;
import 'dart:io';

import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/service_providers.dart';
import 'package:biz/ygo_sound_service.dart';
import 'package:duel_room2/duel_room2.dart';
import 'package:duelink_ai/duelink_ai.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resource_data/ygo_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'room_fixture.dart';

// Identical normal monsters keep opening hands deterministic. All decisions,
// moves, and the opponent's turn are produced by the native rule engine.
class _NormalMonsters extends RoomTestData {
  _NormalMonsters()
    : super(
        DeckInfo(
          deckName: '赛道测试',
          mainDeck: const [DeckCard(code: 101, count: 40)],
        ),
      );

  @override
  CardInfo getCardCached(int code) => CardInfo(
    code: code,
    name: '赛道骑手',
    type: 0x11,
    race: 1,
    attribute: 1,
    level: 4,
    attack: 1700,
    defense: 1200,
  );
}

void main() {
  testWidgets('R2 使用原生 ocgcore 召唤至指定区域并结束回合', (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    YgoSoundService.enabled = false;
    final cards = _NormalMonsters();
    final service =
        AiDuelService(
            lib: DynamicLibrary.open(
              '../../packages/ocgcore/macos/Frameworks/libocgcore.dylib',
            ),
          )
          ..setCardConverter(cards.getCard)
          ..fixedAiHandChoice = 1;
    registerAppLevelOverrides([
      duelServiceProvider.overrideWithValue(service),
      dataServiceProvider.overrideWithValue(cards),
      ygoSettingsProvider.overrideWith(RoomTestSettings.new),
    ]);

    await tester.pumpWidget(
      MaterialApp(
        home: RidingRoomPage(
          args: {
            'uri': Uri.parse('ai://localhost?agent=0&nc=1&ns=1'),
            'username': 'R2',
          },
        ),
      ),
    );

    Future<void> until(Finder finder) async {
      for (var i = 0; i < 150; i++) {
        if (finder.evaluate().isNotEmpty) return;
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 8)),
        );
        await tester.pump(const Duration(milliseconds: 80));
      }
      fail(
        '等待 $finder 超时，当前画面 ${tester.widgetList<Text>(find.byType(Text)).map((t) => t.data).join(" ")}',
      );
    }

    Future<void> click(String label) async {
      final button = find.text(label);
      await until(button);
      await tester.tap(button);
      await tester.pump();
    }

    await click('准备出战');
    await click('石头');
    await click('先攻');
    await until(find.text('结束回合'));
    expect(find.textContaining('TURN  1 '), findsOneWidget);
    final hand = find.byKey(const ValueKey('0_2_0'));
    final scope = ProviderScope.containerOf(
      tester.element(hand),
      listen: false,
    );
    final initial = scope.read(duelBoardProvider).selfHand.length;
    expect(initial, greaterThan(0));
    await tester.tap(hand);
    await click('召唤');
    await until(find.textContaining('选择区域'));
    await tester.tap(find.byKey(const ValueKey('0_4_2')));
    await until(find.text('结束回合'));
    final board = scope.read(duelBoardProvider);
    expect(board.fieldCards['0_4_2']?.code, 101);
    expect(board.selfHand, hasLength(initial - 1));
    await click('结束回合');
    await until(find.textContaining('TURN  2 '));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  }, skip: !Platform.isMacOS);
}
