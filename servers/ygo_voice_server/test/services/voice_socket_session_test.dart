/// VoiceSocketSession 单测：握手消息、信号转发、非法输入、满员与断开清理。
library;

import 'dart:async';
import 'dart:convert';

import 'package:test/test.dart';
import 'package:ygo_voice_server/services/voice_hub.dart';
import 'package:ygo_voice_server/services/voice_socket_session.dart';

void main() {
  late VoiceHub hub;
  late StreamController<dynamic> input;
  late List<Map<String, dynamic>> sent;

  setUp(() {
    hub = VoiceHub(maxPeersPerRoom: 2);
    input = StreamController<dynamic>();
    sent = [];
  });

  tearDown(() async {
    await input.close();
  });

  VoiceSocketSession connect({
    String room = 'room-1',
    String peerId = 'a',
    Stream<dynamic>? incoming,
    List<Map<String, dynamic>> iceServers = const [
      {
        'urls': ['stun:stun.example.test:3478'],
      },
    ],
    int maxSignalBytes = 64 * 1024,
  }) => VoiceSocketSession(
    hub: hub,
    room: room,
    peerId: peerId,
    iceServers: iceServers,
    incoming: incoming ?? input.stream,
    send: sent.add,
    maxSignalBytes: maxSignalBytes,
  );

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  test('加入成功先发 peers 消息，带 self / 已有成员 / iceServers', () async {
    connect();
    await settle();

    expect(sent, [
      {
        'type': 'peers',
        'self': 'a',
        'peers': <String>[],
        'iceServers': [
          {
            'urls': ['stun:stun.example.test:3478'],
          },
        ],
      },
    ]);
  });

  test('加入时已有成员出现在 peers 列表，且原成员收到 peer-joined', () async {
    final sentA = <Map<String, dynamic>>[];
    final inputA = StreamController<dynamic>();
    addTearDown(inputA.close);
    VoiceSocketSession(
      hub: hub,
      room: 'room-1',
      peerId: 'a',
      incoming: inputA.stream,
      send: sentA.add,
    );
    connect(peerId: 'b');
    await settle();

    expect(sent.single['type'], 'peers');
    expect(sent.single['peers'], ['a']);
    expect(sentA.last, {'type': 'peer-joined', 'peer': 'b'});
  });

  test('定向 signal 转发给目标，广播 signal 发给其他成员', () async {
    final sentA = <Map<String, dynamic>>[];
    final inputA = StreamController<dynamic>();
    addTearDown(inputA.close);
    VoiceSocketSession(
      hub: hub,
      room: 'room-1',
      peerId: 'a',
      incoming: inputA.stream,
      send: sentA.add,
    );
    connect(peerId: 'b');
    await settle();

    input.add(
      jsonEncode({
        'type': 'signal',
        'to': 'a',
        'data': {'kind': 'offer', 'sdp': 'v=0'},
      }),
    );
    input.add(
      jsonEncode({
        'type': 'signal',
        'data': {'kind': 'bye'},
      }),
    );
    await settle();

    expect(sentA.last, {
      'type': 'signal',
      'from': 'b',
      'data': {'kind': 'bye'},
    });
    expect(
      sentA.where((m) => m['type'] == 'signal').map((m) => m['from']),
      ['b', 'b'],
    );
    expect(sent.where((m) => m['type'] == 'signal'), isEmpty);
  });

  test('目标不存在时回 error peer_not_found', () async {
    connect();
    await settle();
    sent.clear();

    input.add(
      jsonEncode({
        'type': 'signal',
        'to': 'ghost',
        'data': {'kind': 'offer'},
      }),
    );
    await settle();

    expect(sent, [
      {'type': 'error', 'error': 'peer_not_found', 'to': 'ghost'},
    ]);
  });

  test('ping 回复 pong', () async {
    connect();
    await settle();
    sent.clear();

    input.add(jsonEncode({'type': 'ping'}));
    await settle();

    expect(sent, [
      {'type': 'pong'},
    ]);
  });

  test('非法 JSON / 非对象 / 超长 / 不支持的 type 分别回 error', () async {
    connect(maxSignalBytes: 100);
    await settle();
    sent.clear();

    input.add('not-json');
    input.add('[1,2,3]');
    input.add('x' * 101);
    input.add(jsonEncode({'type': 'unknown'}));
    input.add(jsonEncode({'type': 'signal', 'data': 'oops'}));
    await settle();

    expect(sent.map((m) => m['error']), [
      'invalid_json',
      'invalid_message',
      'message_too_large',
      'unsupported_message',
      'invalid_signal',
    ]);
  });

  test('房间已满：发 fatal error，且忽略后续消息', () async {
    connect(peerId: 'a');
    final inputB = StreamController<dynamic>();
    addTearDown(inputB.close);
    VoiceSocketSession(
      hub: hub,
      room: 'room-1',
      peerId: 'b',
      incoming: inputB.stream,
      send: (_) {},
    );
    await settle();
    sent.clear();

    final fullInput = StreamController<dynamic>();
    final fullSent = <Map<String, dynamic>>[];
    final session = VoiceSocketSession(
      hub: hub,
      room: 'room-1',
      peerId: 'c',
      incoming: fullInput.stream,
      send: fullSent.add,
    );
    expect(session.isClosed, isTrue);
    expect(fullSent, [
      {'type': 'error', 'error': 'room_full', 'fatal': true},
    ]);

    fullInput.add(jsonEncode({'type': 'ping'}));
    await settle();
    expect(fullSent, hasLength(1));
  });

  test('连接断开（流结束）时自动离开房间并通知其他成员', () async {
    final sentA = <Map<String, dynamic>>[];
    final inputA = StreamController<dynamic>();
    addTearDown(inputA.close);
    final sessionA = VoiceSocketSession(
      hub: hub,
      room: 'room-1',
      peerId: 'a',
      incoming: inputA.stream,
      send: sentA.add,
    );
    connect(peerId: 'b');
    await settle();

    await input.close();
    await settle();

    expect(sessionA.isClosed, isFalse);
    expect(hub.peerIdsIn('room-1'), ['a']);

    // 此时房间只剩 a 一人，新成员 c 仍可加入（不会 room_full）。
    final inputC = StreamController<dynamic>();
    addTearDown(inputC.close);
    final sentC = <Map<String, dynamic>>[];
    final sessionC = VoiceSocketSession(
      hub: hub,
      room: 'room-1',
      peerId: 'c',
      incoming: inputC.stream,
      send: sentC.add,
    );
    await settle();
    expect(sessionC.isClosed, isFalse);
    expect(sentC.first['type'], 'peers');
    expect(sentC.first['peers'], ['a']);
    expect(hub.peerIdsIn('room-1'), ['a', 'c']);
  });

  test('dispose 幂等，并清理成员', () async {
    final session = connect(peerId: 'a');
    await settle();

    session.dispose();
    session.dispose();

    expect(session.isClosed, isTrue);
    expect(hub.peerIdsIn('room-1'), isEmpty);
    expect(hub.roomCount, 0);
  });
}
