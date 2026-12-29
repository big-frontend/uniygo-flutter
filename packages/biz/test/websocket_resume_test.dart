import 'dart:io';
import 'dart:typed_data';

import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/duel_service.dart';
import 'package:biz/service_providers.dart';
import 'package:duelink/duelink.dart';
import 'package:duelink_websocket/duelink_websocket.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Room extends DuelRoomNotifier {
  @override
  Future<void> loadDecks() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('WebSocket 断线后由房间控制器通过服务门面重发原昵称和口令', () async {
    SharedPreferences.setMockInitialValues({});
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final sessions = <List<List<int>>>[];
    late WebSocket peer;
    server.transform(WebSocketTransformer()).listen((socket) {
      peer = socket;
      final packets = <List<int>>[];
      sessions.add(packets);
      socket.listen((data) {
        packets.add(data as List<int>);
        if (packets.length == 2) {
          // STOC_JOIN_GAME + STOC_TYPE_CHANGE
          socket.add(Uint8List.fromList([1, 0, 18, 2, 0, 19, 0]));
        }
      });
    });
    final ws = WebSocketDuelService();
    final service = DuelService(
      wsDuelService: ws,
      socketDuelService: WebSocketDuelService(),
      aiDuelService: WebSocketDuelService(),
      puzzleDuelService: WebSocketDuelService(),
    );
    final container = ProviderContainer(
      overrides: [
        duelServiceProvider.overrideWithValue(service),
        duelRoomProvider.overrideWith(_Room.new),
      ],
    );
    addTearDown(container.dispose);
    await service.connect(Uri.parse('ws://127.0.0.1:${server.port}'));
    addTearDown(service.disconnect);
    final room = container.read(duelRoomProvider.notifier)..start();
    final joined = service.onRoomStageChange.firstWhere(
      (s) => s is RoomInLobby,
    );
    service.setPlayerName('Guest');
    service.enterRoom('TM5,NF#demo');
    await joined;
    final dropped = service.onRoomStageChange.firstWhere(
      (s) => s is RoomDisconnected,
    );
    await peer.close(1001, 'background');
    await dropped;
    expect(container.read(duelRoomProvider).stage, isA<RoomDisconnected>());
    final back = service.onRoomStageChange.firstWhere((s) => s is RoomInLobby);
    await room.recoverRoom();
    await back;
    expect(container.read(duelRoomProvider).stage, isA<RoomInLobby>());
    expect(sessions, hasLength(2));
    expect(sessions.first.map((p) => p[2]), [16, 18]);
    expect(sessions.last, equals(sessions.first));
  });

  test('连接失败后仍能用原凭据重试，主动退出后禁止重进', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    var attempts = 0;
    server.listen((request) async {
      if (++attempts == 2) {
        request.response.statusCode = HttpStatus.serviceUnavailable;
        await request.response.close();
        return;
      }
      final socket = await WebSocketTransformer.upgrade(request);
      socket.listen((_) {});
    });
    final ws = WebSocketDuelService();
    addTearDown(ws.disconnect);
    await ws.connect(Uri.parse('ws://127.0.0.1:${server.port}'));
    ws.setPlayerName('Guest');
    ws.enterRoom('demo');
    await expectLater(ws.rejoin(), throwsA(isA<Exception>()));
    expect(ws.canRejoin, isTrue);
    await ws.rejoin();
    expect(attempts, 3);
    await ws.disconnect();
    expect(ws.canRejoin, isFalse);
    await expectLater(ws.rejoin(), throwsStateError);
  });
}
