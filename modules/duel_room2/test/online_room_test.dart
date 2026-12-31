import 'dart:async';
import 'dart:io';
import 'package:biz/service_providers.dart';
import 'package:biz/ygo_sound_service.dart';
import 'package:duel_room2/duel_room2.dart';
import 'package:duel_room2/src/circuit.dart';
import 'package:duelink/duelink.dart';
import 'package:duelink_socket/duelink_socket.dart';
import 'package:flame/game.dart' show GameWidget;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'room_fixture.dart';

/// Socket I/O must use the real clock, while Flutter frames use the test clock.
class _Tcp extends SocketDuelService {
  _Tcp(this.io);
  final Zone io;
  @override
  Future<void> connect(Uri address) => io.run(() => super.connect(address));
  @override
  Future<void> rejoin() => io.run(super.rejoin);
}

void main() => registerRoomTest();

void registerRoomTest({
  Widget Function(Map<String, Object?> args)? route,
  Future<void> Function(WidgetTester tester, bool active)? checkWindow,
}) {
  testWidgets('R2 通过本机 TCP 进房、发车、决斗、换备并接收结算', (tester) async {
    if (route == null) {
      tester.view.physicalSize = const Size(2560, 1386);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }
    SharedPreferences.setMockInitialValues({});
    YgoSoundService.enabled = false;
    late ServerSocket server;
    Socket? peer;
    final frames = <List<int>>[];
    await tester.runAsync(() async {
      server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((socket) {
        peer = socket;
        final pending = <int>[];
        socket.listen((data) {
          pending.addAll(data);
          while (pending.length >= 3) {
            final size = 2 + pending[0] + (pending[1] << 8);
            if (pending.length < size) break;
            frames.add(pending.sublist(2, size));
            pending.removeRange(0, size);
          }
        });
      });
      registerAppLevelOverrides([
        duelServiceProvider.overrideWithValue(_Tcp(Zone.current)),
        dataServiceProvider.overrideWithValue(RoomTestData()),
        ygoSettingsProvider.overrideWith(RoomTestSettings.new),
      ]);
    });
    addTearDown(() async {
      peer?.destroy();
      await server.close();
    });
    Future<void> step() async {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 90));
    }

    Future<void> wait(bool Function() condition, String reason) async {
      for (var i = 0; i < 45 && !condition(); i++) {
        await step();
      }
      expect(condition(), isTrue, reason: '$reason    received $frames');
    }

    Future<void> visible(String text) =>
        wait(() => find.text(text).evaluate().isNotEmpty, text);

    void expectFullViewport() {
      final view = tester.view.physicalSize / tester.view.devicePixelRatio;
      final bounds = tester.getRect(find.byType(Circuit));
      expect(bounds.left, closeTo(0, .5));
      expect(bounds.top, closeTo(0, .5));
      expect(bounds.right, closeTo(view.width, .5));
      expect(bounds.bottom, closeTo(view.height, .5));
    }

    Future<void> tap(Finder button) async {
      await tester.tap(button);
      await step();
    }

    Future<void> send(List<int> data) async {
      peer!.add([data.length & 255, data.length >> 8, ...data]);
      await step();
    }

    Future<void> game(List<int> data) => send([STOC_GAME_MSG, ...data]);
    Future<List<int>> read(int opcode) async {
      await wait(() => frames.isNotEmpty, '缺少指令 $opcode');
      final frame = frames.removeAt(0);
      expect(frame.first, opcode);
      return frame.sublist(1);
    }

    Future<void> start() async {
      await game([
        MSG_START,
        ...const MsgStart(
          playerType: 0,
          life1: 7600,
          life2: 7200,
          deckSize1: 40,
          extraSize1: 0,
          deckSize2: 40,
          extraSize2: 15,
        ).encode(),
      ]);
      await visible('7600');
      await visible('7200');
      await game([MSG_NEW_TURN, 0]);
      await visible('TURN  1     /     我方   ·   准备中');
    }

    final args = <String, Object?>{
      'uri': Uri.parse('tcp://127.0.0.1:${server.port}'),
      'username': 'R2',
      'serverPassword': 'race',
    };
    await tester.pumpWidget(
      MaterialApp(home: route?.call(args) ?? RidingRoomPage(args: args)),
    );
    expect(await read(CTOS_PLAYER_INFO), containsAllInOrder([82, 0, 50, 0]));
    final join = await read(CTOS_JOIN_GAME);
    await send([STOC_TYPE_CHANGE, 0]);
    await visible('准备出战');
    await checkWindow?.call(tester, true);
    expectFullViewport();
    if (route == null) {
      for (final size in [const Size(1600, 1000), const Size(2560, 1440)]) {
        tester.view.physicalSize = size;
        await step();
        expectFullViewport();
      }
    }
    peer!.destroy();
    await visible('重新连接');
    await tap(find.text('重新连接'));
    expect(await read(CTOS_PLAYER_INFO), containsAllInOrder([82, 0, 50, 0]));
    expect(await read(CTOS_JOIN_GAME), join);
    await send([
      STOC_JOIN_GAME,
      0,
      0,
      0,
      0,
      0,
      1,
      5,
      1,
      0,
      0,
      0,
      0,
      0x40,
      0x1f,
      0,
      0,
      5,
      1,
      180,
      0,
    ]);
    await send([STOC_TYPE_CHANGE, 0]);
    await visible('准备出战');
    await tap(find.text('准备出战'));
    await read(CTOS_UPDATE_DECK);
    await read(CTOS_HS_READY);
    await send([STOC_DUEL_START]);
    await send([STOC_SELECT_HAND]);
    await visible('石头');
    await tap(find.text('石头'));
    expect(await read(CTOS_HAND_RESULT), [HandType.rock.value]);
    await send([STOC_HAND_RESULT, 2, 1]);
    await send([STOC_SELECT_TP]);
    await visible('先攻');
    await tap(find.text('先攻'));
    expect(await read(CTOS_TP_RESULT), [1]);
    await start();
    await game([MSG_DRAW, 0, 2, 101, 0, 0, 0, 101, 0, 0, 0]);
    await game([
      MSG_SELECT_IDLE_CMD,
      0,
      1,
      101,
      0,
      0,
      0,
      0,
      CARD_ZONE_HAND,
      1,
      0,
      0,
      0,
      0,
      0,
      0,
      1,
      0,
    ]);
    await visible('结束回合');
    expectFullViewport();
    await tap(find.byKey(const ValueKey('0_2_0')));
    expect(find.text('召唤'), findsNothing);
    await tap(find.byKey(const ValueKey('0_2_1')));
    await visible('召唤');
    await tap(find.text('召唤'));
    expect(await read(CTOS_RESPONSE), [0, 0, 0, 0]);
    await game([MSG_SELECT_IDLE_CMD, 0, 0, 0, 0, 0, 0, 0, 1, 1, 0]);
    await visible('结束回合');
    await tap(find.text('结束回合'));
    expect(await read(CTOS_RESPONSE), [7, 0, 0, 0]);
    await game([MSG_SELECT_PLACE, 0, 2, 0xfc, 255, 255, 255]);
    await visible('选择区域    0 / 2');
    await tap(find.byKey(const ValueKey('0_4_0')));
    expect(frames, isEmpty);
    await tap(find.byKey(const ValueKey('0_4_1')));
    expect(await read(CTOS_RESPONSE), [0, 4, 0, 0, 4, 1]);
    await game([MSG_SELECT_POSITION, 0, 101, 0, 0, 0, 5]);
    await visible('表侧守备');
    await tap(find.text('表侧守备'));
    expect(await read(CTOS_RESPONSE), [4, 0, 0, 0]);
    // A facedown card can have a nonzero code in a local provider. Hide it
    // even then, and let the user pick that slot without disclosing it.
    await game([
      MSG_MOVE,
      101,
      0,
      0,
      0,
      0,
      CARD_ZONE_HAND,
      1,
      0,
      0,
      CARD_ZONE_MZONE,
      0,
      1,
      0,
      0,
      0,
      0,
    ]);
    await game([
      MSG_MOVE,
      103,
      0,
      0,
      0,
      1,
      CARD_ZONE_HAND,
      0,
      0,
      1,
      CARD_ZONE_MZONE,
      0,
      8,
      0,
      0,
      0,
      0,
    ]);
    await visible('盖放');
    await tap(find.byKey(const ValueKey('1_4_0')));
    await visible('未公开卡片');
    expect(find.text('骑手 103'), findsNothing);
    await game([
      MSG_SELECT_BATTLE_CMD,
      0,
      0,
      1,
      101,
      0,
      0,
      0,
      0,
      CARD_ZONE_MZONE,
      0,
      0,
      1,
      1,
    ]);
    await visible('结束回合');
    await tap(find.byKey(const ValueKey('0_4_0')));
    await visible('攻击');
    await tap(find.text('攻击'));
    expect(await read(CTOS_RESPONSE), [1, 0, 0, 0]);
    await game([
      MSG_SELECT_CARD,
      0,
      1,
      1,
      1,
      1,
      0,
      0,
      0,
      0,
      1,
      CARD_ZONE_MZONE,
      0,
      8,
    ]);
    await visible('请选择 1 张卡');
    await tap(find.byKey(const ValueKey('1_4_0')));
    expect(await read(CTOS_RESPONSE), [1, 0]);
    await game([
      MSG_ATTACK,
      0,
      CARD_ZONE_MZONE,
      0,
      1,
      1,
      CARD_ZONE_MZONE,
      0,
      8,
    ]);
    await game([MSG_DAMAGE, 1, 0xc8, 0, 0, 0]);
    await visible('7000');
    await game([
      MSG_SELECT_CHAIN,
      0,
      1,
      1,
      ...List.filled(8, 0),
      0,
      0,
      101,
      0,
      0,
      0,
      0,
      CARD_ZONE_GRAVE,
      0,
      1,
      0,
      0,
      0,
      0,
    ]);
    await visible('不连锁');
    await tap(find.text('不连锁'));
    expect(await read(CTOS_RESPONSE), [255, 255, 255, 255]);
    // A single source may offer two chain effects. Select the second one.
    await game([
      MSG_SELECT_CHAIN,
      0,
      2,
      1,
      ...List.filled(8, 0),
      for (var i = 0; i < 2; i++) ...[
        0,
        0,
        101,
        0,
        0,
        0,
        0,
        CARD_ZONE_MZONE,
        0,
        1,
        0,
        0,
        0,
        0,
      ],
    ]);
    await visible('选择连锁效果');
    await tap(find.byKey(const ValueKey('r2-choice-1')));
    await tap(find.text('确认'));
    expect(await read(CTOS_RESPONSE), [1, 0, 0, 0]);
    await game([MSG_SELECT_YES_NO, 0, 0, 0, 0, 0]);
    await visible('是');
    await tap(find.text('是'));
    expect(await read(CTOS_RESPONSE), [1, 0, 0, 0]);
    await game([MSG_ANNOUNCE_ATTRIB, 0, 2, 7, 0, 0, 0]);
    await visible('宣言属性   0 / 2');
    for (final i in [0, 2]) {
      await tap(find.byKey(ValueKey('r2-choice-$i')));
    }
    await tap(find.text('确认'));
    expect(await read(CTOS_RESPONSE), [5, 0, 0, 0]);
    await game([
      MSG_SORT_CARD,
      0,
      3,
      for (int i = 0; i < 3; i++) ...[101 + i, 0, 0, 0, 0, CARD_ZONE_DECK, i],
    ]);
    await visible('依次选择卡片排序    0 / 3');
    for (final i in [2, 0, 1]) {
      await tap(find.byKey(ValueKey('r2-choice-$i')));
    }
    await tap(find.text('确认'));
    expect(await read(CTOS_RESPONSE), [1, 2, 0]);
    // Two disclosed copies must preserve the original graveyard indices.
    for (var i = 0; i < 2; i++) {
      await game([
        MSG_MOVE,
        101,
        0,
        0,
        0,
        0,
        CARD_ZONE_DECK,
        0,
        0,
        0,
        CARD_ZONE_GRAVE,
        i,
        1,
        0,
        0,
        0,
        0,
      ]);
    }
    await visible('墓地 2');
    await tap(find.byKey(const ValueKey('self_grave')));
    await tap(find.byKey(const ValueKey('self_grave-1')));
    await visible('#101');
    expect(find.byKey(const ValueKey('self_grave-0')), findsOneWidget);
    await tap(find.byKey(const ValueKey('opp_extra')));
    await visible('另有 15 张未公开');
    await game([
      MSG_CONFIRM_DECKTOP,
      0,
      2,
      for (int i = 0; i < 2; i++) ...[101 + i, 0, 0, 0, 0, CARD_ZONE_DECK, i],
    ]);
    await visible('已查看');
    await tap(find.text('已查看'));
    expect(frames, isEmpty);
    await game([MSG_WIN, 0, 1]);
    await send([STOC_CHANGE_SIDE]);
    await visible('进入换备');
    await tap(find.text('进入换备'));
    await visible('确认换备');
    expectFullViewport();
    await tap(find.byKey(const ValueKey('siding-main-0')));
    await tap(find.byKey(const ValueKey('siding-side-0')));
    await tap(find.text('确认换备'));
    expect(await read(CTOS_UPDATE_DECK), [
      1,
      0,
      0,
      0,
      1,
      0,
      0,
      0,
      102,
      0,
      0,
      0,
      101,
      0,
      0,
      0,
    ]);
    await read(CTOS_HS_READY);
    await send([STOC_DUEL_START]);
    await start();
    await game([MSG_WIN, 1, 1]);
    await send([STOC_DUEL_END]);
    peer!.destroy();
    await visible('败北');
    expectFullViewport();
    expect(find.text('赛道连接中断'), findsNothing);
    if (route != null) {
      expect(find.textContaining('无法启动 3D 赛道'), findsNothing);
      expect(find.byType(RidingRoomPage), findsOneWidget);
      expect(find.byWidgetPredicate((w) => w is GameWidget), findsOneWidget);
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await step();
    await checkWindow?.call(tester, false);
  });
}
