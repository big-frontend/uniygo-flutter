import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:voice_chat/voice_chat.dart';

/// 内存模拟服务端：复刻 VoiceHub / VoiceSocketSession 的房间与转发行为。
class _FakeVoiceServer {
  _FakeVoiceServer({this.maxPeers = 2});

  final int maxPeers;
  final Map<String, Map<String, _FakeSocket>> rooms = {};

  VoiceSignalingSocket connect(Uri uri) {
    final room = uri.queryParameters['room']!;
    final peer = uri.queryParameters['peer']!;
    final peers = rooms.putIfAbsent(room, () => {});
    if (!peers.containsKey(peer) && peers.length >= maxPeers) {
      final rejected = _FakeSocket(this, room, peer, joined: false);
      scheduleMicrotask(
        () => rejected.deliver(
          jsonEncode({'type': 'error', 'error': 'room_full', 'fatal': true}),
        ),
      );
      return rejected;
    }
    final others = peers.keys.where((id) => id != peer).toList();
    final socket = _FakeSocket(this, room, peer, joined: true);
    peers[peer] = socket;
    scheduleMicrotask(() {
      for (final other in others) {
        peers[other]?.deliver(
          jsonEncode({'type': 'peer-joined', 'peer': peer}),
        );
      }
      socket.deliver(
        jsonEncode({
          'type': 'peers',
          'self': peer,
          'peers': others,
          'iceServers': [
            {
              'urls': ['stun:stun.example.test:3478'],
            },
          ],
        }),
      );
    });
    return socket;
  }

  void relay(String room, String from, Map<String, dynamic> message) {
    final peers = rooms[room];
    if (peers == null) return;
    if (message['type'] != 'signal') return;
    final out = jsonEncode({
      'type': 'signal',
      'from': from,
      'data': message['data'],
    });
    final to = message['to'] as String?;
    if (to != null && to.isNotEmpty) {
      peers[to]?.deliver(out);
    } else {
      for (final entry in peers.entries) {
        if (entry.key != from) entry.value.deliver(out);
      }
    }
  }

  void leave(String room, String peer, _FakeSocket socket) {
    final peers = rooms[room];
    if (peers == null || !identical(peers[peer], socket)) return;
    peers.remove(peer);
    for (final other in peers.values) {
      other.deliver(jsonEncode({'type': 'peer-left', 'peer': peer}));
    }
  }
}

class _FakeSocket implements VoiceSignalingSocket {
  _FakeSocket(this.server, this.room, this.peer, {required this.joined});

  final _FakeVoiceServer server;
  final String room;
  final String peer;
  final bool joined;
  final _incoming = StreamController<String>();
  final List<Map<String, dynamic>> sent = [];
  bool closed = false;

  @override
  Stream<String> get messages => _incoming.stream;

  @override
  void send(String data) {
    if (closed) throw StateError('socket closed');
    final message = jsonDecode(data) as Map<String, dynamic>;
    sent.add(message);
    server.relay(room, peer, message);
  }

  void deliver(String data) {
    if (!_incoming.isClosed) _incoming.add(data);
  }

  @override
  Future<void> close() async {
    if (closed) return;
    closed = true;
    if (joined) server.leave(room, peer, this);
    await _incoming.close();
  }
}

class _ManualSocket implements VoiceSignalingSocket {
  final _incoming = StreamController<String>();
  final List<Map<String, dynamic>> sent = [];
  bool closed = false;

  @override
  Stream<String> get messages => _incoming.stream;

  @override
  void send(String data) {
    if (closed) throw StateError('socket closed');
    sent.add(jsonDecode(data) as Map<String, dynamic>);
  }

  void emit(Map<String, dynamic> message) => _incoming.add(jsonEncode(message));

  void emitRaw(String raw) => _incoming.add(raw);

  void emitDone() => _incoming.close();

  @override
  Future<void> close() async {
    closed = true;
    if (!_incoming.isClosed) await _incoming.close();
  }
}

class _FakeEngine implements VoiceMediaEngine {
  bool opened = false;
  bool closed = false;
  bool muted = false;
  List<VoiceIceServer> iceServers = const [];
  final Map<String, _FakePeerMedia> peers = {};

  @override
  Future<void> open(List<VoiceIceServer> iceServers) async {
    opened = true;
    this.iceServers = iceServers;
  }

  @override
  Future<VoicePeerMedia> createPeer(String remotePeerId) async {
    final peer = _FakePeerMedia(remotePeerId);
    peers[remotePeerId] = peer;
    return peer;
  }

  @override
  Future<void> setMuted(bool muted) async {
    this.muted = muted;
  }

  @override
  Future<void> close() async {
    closed = true;
  }
}

class _FakePeerMedia implements VoicePeerMedia {
  _FakePeerMedia(this.remotePeerId);

  final String remotePeerId;
  final _candidates = StreamController<Map<String, dynamic>>.broadcast();
  final List<Map<String, dynamic>> addedCandidates = [];
  String? remoteSdp;
  bool? remoteIsOffer;
  bool offerCreated = false;
  bool disposed = false;

  @override
  Stream<Map<String, dynamic>> get localCandidates => _candidates.stream;

  void emitCandidate(String candidate) {
    _candidates.add({
      'candidate': candidate,
      'sdpMid': '0',
      'sdpMLineIndex': 0,
    });
  }

  @override
  Future<String> createOffer() async {
    offerCreated = true;
    return 'offer@$remotePeerId';
  }

  @override
  Future<String> createAnswer() async => 'answer@$remotePeerId';

  @override
  Future<void> setRemoteDescription(String sdp, {required bool isOffer}) async {
    remoteSdp = sdp;
    remoteIsOffer = isOffer;
  }

  @override
  Future<void> addRemoteCandidate(Map<String, dynamic> candidate) async {
    addedCandidates.add(candidate);
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    if (!_candidates.isClosed) await _candidates.close();
  }
}

Future<void> settle([int rounds = 12]) async {
  for (var i = 0; i < rounds; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

VoiceCallController controllerWith(
  VoiceMediaEngine engine,
  VoiceSignalingSocket Function(Uri) factory,
) => VoiceCallController(
  endpoint: VoiceEndpoint.fromBase(Uri.parse('ws://voice.test')),
  engine: engine,
  socketFactory: factory,
);

void main() {
  test('A 先进入房间：打开麦克风、进入 connected、不主动发起 offer', () async {
    final server = _FakeVoiceServer();
    final engineA = _FakeEngine();
    final a = controllerWith(engineA, server.connect);

    await a.join(room: 'r1', peerId: 'a');
    expect(a.state, VoiceCallState.joining);
    await settle();

    expect(a.state, VoiceCallState.connected);
    expect(a.selfId, 'a');
    expect(engineA.opened, isTrue);
    expect(engineA.iceServers.single.urls, ['stun:stun.example.test:3478']);
    expect(engineA.peers, isEmpty);
    expect(a.peerIds, isEmpty);

    await a.leave();
    expect(a.state, VoiceCallState.idle);
    expect(engineA.closed, isTrue);
  });

  test('后加入者向已有成员发起 offer，已有成员应答，候选双向交换', () async {
    final server = _FakeVoiceServer();
    final engineA = _FakeEngine();
    final engineB = _FakeEngine();
    final a = controllerWith(engineA, server.connect);
    final b = controllerWith(engineB, server.connect);

    await a.join(room: 'r2', peerId: 'a');
    await settle();
    await b.join(room: 'r2', peerId: 'b');
    await settle();

    expect(b.state, VoiceCallState.connected);
    expect(b.peerIds, ['a']);
    expect(a.peerIds, ['b']);

    final peerOnB = engineB.peers['a']!;
    final peerOnA = engineA.peers['b']!;
    expect(peerOnB.offerCreated, isTrue);
    expect(peerOnA.offerCreated, isFalse);
    // A 收到 B 的 offer（B 的媒体侧 remotePeerId=a）并应答；B 收到 A 的 answer。
    expect(peerOnA.remoteSdp, 'offer@a');
    expect(peerOnA.remoteIsOffer, isTrue);
    expect(peerOnB.remoteSdp, 'answer@b');
    expect(peerOnB.remoteIsOffer, isFalse);

    // 候选双向透传。
    peerOnA.emitCandidate('cand-a');
    peerOnB.emitCandidate('cand-b');
    await settle();
    expect(peerOnB.addedCandidates.single['candidate'], 'cand-a');
    expect(peerOnA.addedCandidates.single['candidate'], 'cand-b');
  });

  test('早于 offer 到达的候选先入队，设置远端描述后按序补加', () async {
    final socket = _ManualSocket();
    final engine = _FakeEngine();
    final call = controllerWith(engine, (_) => socket);

    await call.join(room: 'r3', peerId: 'me');
    await settle();
    socket.emit({
      'type': 'peers',
      'self': 'me',
      'peers': <String>[],
      'iceServers': <Map<String, dynamic>>[],
    });
    await settle();

    socket.emit({
      'type': 'signal',
      'from': 'x',
      'data': {
        'kind': 'candidate',
        'candidate': 'early-candidate',
        'sdpMid': '0',
        'sdpMLineIndex': 0,
      },
    });
    socket.emit({
      'type': 'signal',
      'from': 'x',
      'data': {'kind': 'offer', 'sdp': 'sdp-x'},
    });
    await settle();

    final peer = engine.peers['x']!;
    expect(peer.remoteSdp, 'sdp-x');
    expect(peer.remoteIsOffer, isTrue);
    expect(peer.addedCandidates.single['candidate'], 'early-candidate');
    // 回发了 answer 给 x。
    expect(
      socket.sent.where(
        (m) =>
            m['type'] == 'signal' &&
            m['to'] == 'x' &&
            (m['data'] as Map<String, dynamic>)['kind'] == 'answer',
      ),
      hasLength(1),
    );

    // 非法 JSON 等消息被忽略，不影响状态。
    socket.emitRaw('garbage');
    await settle();
    expect(call.state, VoiceCallState.connected);
  });

  test('静音切换只改本地引擎状态并通知监听者', () async {
    final server = _FakeVoiceServer();
    final engine = _FakeEngine();
    final a = controllerWith(engine, server.connect);
    var notified = 0;
    a.addListener(() => notified++);

    await a.join(room: 'r4', peerId: 'a');
    await settle();
    notified = 0;

    await a.toggleMute();
    expect(a.muted, isTrue);
    expect(engine.muted, isTrue);
    expect(notified, 1);

    await a.toggleMute();
    expect(a.muted, isFalse);
    expect(engine.muted, isFalse);
    expect(notified, 2);
  });

  test('一方退出：对端收到 bye / peer-left 并释放媒体连接', () async {
    final server = _FakeVoiceServer();
    final engineA = _FakeEngine();
    final engineB = _FakeEngine();
    final a = controllerWith(engineA, server.connect);
    final b = controllerWith(engineB, server.connect);

    await a.join(room: 'r5', peerId: 'a');
    await settle();
    await b.join(room: 'r5', peerId: 'b');
    await settle();

    await b.leave();
    expect(b.state, VoiceCallState.idle);
    expect(engineB.closed, isTrue);
    expect(engineB.peers['a']!.disposed, isTrue);
    await settle();

    expect(a.state, VoiceCallState.connected);
    expect(a.peerIds, isEmpty);
    expect(engineA.peers['b']!.disposed, isTrue);
  });

  test('房间已满（fatal error）进入 failed 并给出中文原因', () async {
    final server = _FakeVoiceServer(maxPeers: 1);
    final engineA = _FakeEngine();
    final engineC = _FakeEngine();
    final a = controllerWith(engineA, server.connect);
    final c = controllerWith(engineC, server.connect);

    await a.join(room: 'r6', peerId: 'a');
    await settle();
    await c.join(room: 'r6', peerId: 'c');
    await settle();

    expect(c.state, VoiceCallState.failed);
    expect(c.error, '语音房间人数已满');
    expect(engineC.opened, isFalse);
    expect(c.inCall, isFalse);
  });

  test('信令连接中断：进入 failed 并释放麦克风', () async {
    final socket = _ManualSocket();
    final engine = _FakeEngine();
    final call = controllerWith(engine, (_) => socket);
    await call.join(room: 'r7', peerId: 'me');
    await settle();
    socket.emit({
      'type': 'peers',
      'self': 'me',
      'peers': <String>[],
      'iceServers': <Map<String, dynamic>>[],
    });
    await settle();
    expect(call.state, VoiceCallState.connected);

    socket.emitDone();
    await settle();

    expect(call.state, VoiceCallState.failed);
    expect(call.error, contains('信令'));
    expect(engine.closed, isTrue);
  });

  test('信令服务地址错误：进入 failed 并提示无法连接', () async {
    final engine = _FakeEngine();
    final call = controllerWith(engine, (_) => throw StateError('boom'));
    await call.join(room: 'r8', peerId: 'me');
    await settle();

    expect(call.state, VoiceCallState.failed);
    expect(call.error, contains('无法连接'));
  });
}
