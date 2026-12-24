import 'package:biz/duel/field/action_menu_provider.dart';
import 'package:biz/duel/field/inspector_provider.dart';
import 'package:biz/duel/field/select_provider.dart';
import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/duel/states/duel_room_state.dart';
import 'package:biz/duel/states/field_card.dart';
import 'package:biz/duel/states/duel_menu.dart';
import 'package:biz/widgets/hidden_zone_placeholder.dart';
import 'package:biz/widgets/card_image.dart';
import 'package:duel_room2/field/widgets/hud/hand_cards_bar.dart';
import 'package:biz/replay/duel_recording.dart';
import 'package:biz/replay/replay_duel_service.dart';
import 'package:biz/replay/replay_playback.dart';
import 'package:biz/service_providers.dart';
import 'package:biz/ygo_data_service.dart';
import 'package:biz/ygo_sound_service.dart';
import 'package:duel_room2/field/duel_field_page.dart';
import 'package:duel_room2/field/widgets/inspector/multi_card_inspector.dart';
import 'package:duelink/duelink.dart' hide CardInfo;
import 'package:flutter/material.dart';
import 'package:flutter_portal/flutter_portal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:resource_data/ygo_data.dart' show CardInfo;

class _DataService implements YgoDataService {
  @override
  Future<CardInfo?> getCard(int code) async => null;
  @override
  CardInfo? getCardCached(int code) => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ObserverRoom extends DuelRoomNotifier {
  @override
  DuelRoomState build() => const DuelRoomState(selfType: PlayerType.observer);
}

class _LiveService implements IDuelService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('R2 未知队友手牌使用卡背，公开后才显示卡面', (tester) async {
    Future<void> snapshot(List<int> codes) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: HandCardsBar(handCodes: codes)),
      ),
    );
    await snapshot([0, 0]);
    expect(find.byType(CardImage), findsNothing);
    expect(
      find.byWidgetPredicate((w) => w is CustomPaint && w.painter != null),
      findsNWidgets(2),
    );
    await snapshot([1001, 0]);
    expect(find.byType(CardImage), findsOneWidget);
    expect(
      find.byWidgetPredicate((w) => w is CustomPaint && w.painter != null),
      findsOneWidget,
    );
  });
  for (final knownCards in [false, true]) {
    testWidgets('R2 区域数量包含未公开卡片（部分公开=$knownCards）', (tester) async {
      final taps = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                MultiCardInspector(
                  multiCardKey: 'opp_extra',
                  cards: knownCards
                      ? const [MultiCardEntry(sequence: 0, code: 1001)]
                      : const [],
                  hiddenCount: 3,
                  selectedCardSequence: null,
                  onCardTap: (_, code) => taps.add(code),
                  onClose: () {},
                  cardNameBuilder: (_) => '公开卡片',
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('3 张'), findsOneWidget);
      if (knownCards) {
        expect(find.text('另有 2 张未公开卡片'), findsOneWidget);
        await tester.tap(find.text('公开卡片'));
        expect(taps, [1001]);
      } else {
        expect(find.text('该区域有 3 张里侧卡片，无法查看'), findsOneWidget);
        await tester.tap(find.byType(HiddenZonePlaceholder));
        expect(taps, isEmpty);
      }
    });
  }
  for (final replay in [true, false]) {
    testWidgets('R2 ${replay ? '回放不可点卡或改变选择' : '观众可检视公开卡片但不能开操作菜单'}', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      YgoSoundService.enabled = false;
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final playback = ReplayPlayback(
        DuelRecording(
          id: 'r2',
          title: 'r2',
          createdAt: DateTime(2026),
          durationMs: 0,
          selfName: '我',
          opponentName: '对手',
          didWin: false,
          finished: true,
          turnCount: 1,
          messages: const [],
        ),
      );
      final IDuelService service = replay
          ? ReplayDuelService(playback)
          : _LiveService();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            duelServiceProvider.overrideWithValue(service),
            dataServiceProvider.overrideWithValue(_DataService()),
            duelRoomProvider.overrideWith(_ObserverRoom.new),
          ],
          child: const MaterialApp(
            home: Portal(child: Scaffold(body: DuelFieldPage([]))),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      final field = find.byType(DuelFieldPage);
      final scope = ProviderScope.containerOf(tester.element(field));
      final before = scope.read(selectProvider);
      final dynamic page = tester.state(field);
      page.handleHandCardTap(0, 1001);
      page.handleFieldCardTap(
        const FieldCard(
          code: 1001,
          controller: 0,
          zone: 4,
          sequence: 0,
          position: 1,
        ),
        1001,
      );
      page.inspectCard(1001);
      page.handleZoneInspect('self_grave');
      page.inspectMultiCardCard(0, 1001);
      expect(scope.read(inspectorProvider).showInspector, !replay);
      expect(
        scope.read(inspectorProvider).multiCardKey,
        replay ? null : 'self_grave',
      );
      expect(scope.read(selectProvider), same(before));
      expect(scope.read(actionMenuProvider), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      playback.dispose();
    });
  }
}
