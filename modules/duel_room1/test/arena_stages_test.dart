import 'package:biz/widgets/duel_session.dart';
import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/duel/states/duel_room_state.dart';
import 'package:duel_room1/end/end_page.dart';
import 'package:biz/widgets/card_image.dart';
import 'package:duel_room1/hand/hand_page.dart';
import 'package:duel_room1/side_decking/side_decking_page.dart';
import 'package:duel_room1/turn/turn_page.dart';
import 'package:duelink/duelink.dart' hide CardInfo;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resource_data/card_info.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Room extends DuelRoomNotifier {
  _Room(this.initial);
  final DuelRoomState initial;
  final hands = <HandType>[];
  final orders = <bool>[];
  int _confirmations = 0;

  @override
  DuelRoomState build() => initial;
  @override
  void sendHand(HandType hand) {
    hands.add(hand);
    state = state.copyWith(myHandResult: hand.value);
  }

  void draw() {
    state = state.copyWith(
      stage: const RoomHandResult(myHand: 2, opponentHand: 2),
      myHandResult: 2,
      opponentHandResult: 2,
    );
  }

  void retry() {
    state = state.copyWith(
      stage: const RoomSelectingHand(),
      myHandResult: null,
      opponentHandResult: null,
    );
  }

  @override
  void sendTp(bool first) => orders.add(first);
  @override
  Future<String?> confirmSiding() async {
    _confirmations++;
    state = state.copyWith(sidingSubmitted: true);
    return null;
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> show(
    WidgetTester t,
    _Room room,
    Widget page, {
    Size size = const Size(1280, 800),
  }) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      ProviderScope(
        overrides: [duelRoomProvider.overrideWith(() => room)],
        child: MaterialApp(home: Scaffold(body: page)),
      ),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 380));
  }

  testWidgets('出拳后禁止重复提交，平局后可以重新出拳', (t) async {
    final room = _Room(const DuelRoomState(stage: RoomSelectingHand()));
    await show(t, room, const HandPage(), size: const Size(360, 640));
    expect(find.text('5 秒后自动选择'), findsOneWidget);
    await t.tap(find.text('石头'));
    await t.pump();
    await t.tap(find.text('布'));
    expect(room.hands, [HandType.rock]);
    expect(find.text('已出石头，等待对方出拳…'), findsOneWidget);
    room.draw();
    await t.pump();
    expect(find.text('双方平局'), findsOneWidget);
    room.retry();
    await t.pump();
    await t.tap(find.text('剪刀'));
    expect(room.hands, [HandType.rock, HandType.scissors]);
  });

  testWidgets('选择后攻后锁定行动顺序', (t) async {
    final room = _Room(const DuelRoomState(stage: RoomSelectingTurn()));
    await show(t, room, const TurnPage(), size: const Size(812, 375));
    await t.tap(find.text('后攻'));
    await t.pump();
    await t.tap(find.text('先攻'));
    expect(room.orders, [false]);
    expect(find.text('已选择后攻，等待决斗开始…'), findsOneWidget);
  });

  for (final entry in [
    (winner: 0, role: PlayerType.player1, title: '胜利', siding: true),
    (winner: 1, role: PlayerType.player1, title: '失败', siding: false),
    (winner: 2, role: PlayerType.player1, title: '平局', siding: false),
    (winner: 1, role: PlayerType.observer, title: '决斗结束', siding: false),
  ]) {
    testWidgets('结算 ${entry.title} 显示正确出口并标注胜者', (t) async {
      final room = _Room(
        DuelRoomState(
          selfType: entry.role,
          stage: entry.siding ? const RoomSideDecking() : const RoomDuelEnded(),
        ),
      );
      var action = '';
      await show(
        t,
        room,
        DuelResultPage(
          result: {
            'winPlayer': entry.winner,
            'didWin': entry.winner == 0,
            'selfName': '甲',
            'opponentName': '乙',
            'reason': 1,
            'selfLp': 4800,
            'opponentLp': 0,
          },
          onAction: () => action = 'home',
          onDismissed: () => action = 'side',
        ),
        size: const Size(360, 600),
      );
      expect(find.text(entry.title), findsOneWidget);
      expect(
        find.byIcon(Icons.emoji_events_outlined),
        entry.winner == 2 ? findsNothing : findsOneWidget,
      );
      expect(find.text('结束原因：LP 归零'), findsOneWidget);
      await t.tap(find.text(entry.siding ? '进入换备阶段' : '返回首页'));
      expect(action, entry.siding ? 'side' : 'home');
    });
  }

  testWidgets('卡图支持长按检视，提交后保留双方准备状态和卡组快照', (t) async {
    const deck = (
      main: [CardInfo(code: 70095154, type: 0x21, name: '电子龙', desc: '卡片详情')],
      extra: <CardInfo>[],
      side: <CardInfo>[],
    );
    final room = _Room(
      const DuelRoomState(
        selfType: PlayerType.player2,
        players: [PlayerInfo(name: '对手 B', pos: 0, ready: true)],
        stage: RoomSideDecking(),
        sidingDeck: deck,
        sidingBaseline: deck,
      ),
    );
    await show(t, room, const SideDeckingPage(), size: const Size(844, 390));
    expect(find.text('对手 B'), findsOneWidget);
    expect(find.text('已准备'), findsOneWidget);
    await t.longPress(find.byType(CardImage));
    await t.pumpAndSettle();
    expect(find.text('卡片详情'), findsOneWidget);
    await t.tap(find.byType(CloseButton));
    await t.pumpAndSettle();
    await t.tap(find.text('确认换备'));
    await t.pumpAndSettle();
    expect(find.text('已提交'), findsOneWidget);
    expect(find.text('已准备'), findsOneWidget);
    expect(find.byType(CardImage), findsOneWidget);
    expect(find.text('对手已准备，等待提交确认'), findsOneWidget);
  });

  for (final size in const [
    Size(844, 390),
    Size(1180, 820),
    Size(1024, 576),
    Size(2560, 1440),
  ]) {
    testWidgets('结算 $size 三个操作等宽且同排', (t) async {
      await show(
        t,
        _Room(
          const DuelRoomState(
            stage: RoomDuelEnded(),
            selfType: PlayerType.player1,
          ),
        ),
        DuelSession(
          args: {'uri': Uri.parse('tcp://localhost:7911')},
          builder: (_) => DuelResultPage(
            result: const {'winPlayer': 0, 'didWin': true, 'reason': 1},
            onReplay: () {},
            onAction: () {},
          ),
        ),
        size: size,
      );
      final buttons = [
        for (final label in ['再来一局', '看回放', '返回首页'])
          t.getRect(find.widgetWithText(TextButton, label).hitTestable()),
      ];
      for (var i = 1; i < buttons.length; i++) {
        expect(buttons[i].top, closeTo(buttons.first.top, .01));
        expect(buttons[i].width, closeTo(buttons.first.width, .01));
        expect(buttons[i].left, greaterThan(buttons[i - 1].right));
      }
    });

    testWidgets('结算 $size 可查看结束原因、回放和返回', (t) async {
      await show(
        t,
        _Room(const DuelRoomState(stage: RoomDuelEnded())),
        DuelResultPage(
          result: const {'winPlayer': 0, 'didWin': true, 'reason': 1},
          onReplay: () {},
          onAction: () {},
        ),
        size: size,
      );
      expect(find.text('结束原因：LP 归零').hitTestable(), findsOneWidget);
      expect(find.text('看回放').hitTestable(), findsOneWidget);
      expect(find.text('返回首页').hitTestable(), findsOneWidget);
    });
  }

  for (final width in [360.0, 667.0, 1180.0, 1280.0, 2560.0]) {
    testWidgets('$width 宽换备校验数量并按类型移回额外卡组', (t) async {
      const deck = (
        main: [CardInfo(code: 1, type: 0x11, name: '星光')],
        extra: [CardInfo(code: 2, type: 0x41, name: '融合')],
        side: <CardInfo>[],
      );
      final room = _Room(
        const DuelRoomState(
          selfType: PlayerType.player1,
          stage: RoomSideDecking(),
          sidingDeck: deck,
          sidingBaseline: deck,
        ),
      );
      await show(
        t,
        room,
        const SideDeckingPage(),
        size: Size(
          width,
          <double, double>{667: 320, 1180: 820, 2560: 1440}[width] ?? 720,
        ),
      );
      if (width == 667) {
        expect(find.text('星光').hitTestable(), findsOneWidget);
        expect(find.text('确认换备').hitTestable(), findsOneWidget);
        await t.ensureVisible(find.text('融合'));
        await t.pumpAndSettle();
      }
      await t.tap(find.text('融合'));
      await t.pump();
      expect(find.text('→ 额外'), findsOneWidget);
      await t.tap(find.text('确认换备'));
      expect(room._confirmations, 0);
      await t.ensureVisible(find.text('→ 额外'));
      await t.pumpAndSettle();
      await t.tap(find.text('→ 额外'));
      await t.pump();
      await t.tap(find.text('确认换备'));
      await t.pumpAndSettle();
      expect(room._confirmations, 1);
      expect(find.text('换备完成，等待对手'), findsOneWidget);
      await t.tap(find.text('重置并重新换备'));
      await t.pump();
      expect(find.text('确认换备'), findsOneWidget);
    });
  }
}
