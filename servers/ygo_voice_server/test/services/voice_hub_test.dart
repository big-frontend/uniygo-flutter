/// VoiceHub 单测：加入 / 重连 / 容量限制 / 定向与广播转发 / 离开清理。
library;

import 'package:test/test.dart';
import 'package:ygo_voice_server/services/voice_hub.dart';

void main() {
  late VoiceHub hub;
  late Map<String, List<Map<String, dynamic>>> inbox;

  setUp(() {
    hub = VoiceHub(maxPeersPerRoom: 2);
    inbox = {};
  });

  VoicePeer peer(String id) => VoicePeer(
    id: id,
    send: (m) => inbox.putIfAbsent(id, () => []).add(m),
  );

  test('加入房间返回已有成员，并向其他成员广播 peer-joined', () {
    expect(hub.join('room-1', peer('a')), isEmpty);
    expect(hub.join('room-1', peer('b')), ['a']);

    expect(inbox['a'], [
      {'type': 'peer-joined', 'peer': 'b'},
    ]);
    expect(inbox['b'], isNull);
    expect(hub.peerIdsIn('room-1'), ['a', 'b']);
    expect(hub.roomCount, 1);
  });

  test('房间满员时抛出 room_full', () {
    hub.join('room-1', peer('a'));
    hub.join('room-1', peer('b'));

    expect(
      () => hub.join('room-1', peer('c')),
      throwsA(
        isA<VoiceHubException>().having((e) => e.code, 'code', 'room_full'),
      ),
    );
    expect(hub.peerIdsIn('room-1'), ['a', 'b']);
  });

  test('同 id 重复加入视为重连：替换连接、不占名额、不广播', () {
    hub.join('room-1', peer('a'));
    hub.join('room-1', peer('b'));
    inbox.clear();

    final oldSent = <Map<String, dynamic>>[];
    final oldA = VoicePeer(id: 'a', send: oldSent.add);
    final newSent = <Map<String, dynamic>>[];
    final newA = VoicePeer(id: 'a', send: newSent.add);
    expect(hub.join('room-1', oldA), ['b']);
    expect(hub.join('room-1', newA), ['b']);
    expect(hub.peerIdsIn('room-1'), ['a', 'b']);
    expect(inbox, isEmpty);

    // 重连后广播与转发只发给新连接，旧连接的 send 不再被调用（包括
    // 被替换瞬间）。
    oldSent.clear();
    inbox.clear();
    hub.relay('room-1', 'b', null, {'kind': 'ping'});
    expect(oldSent, isEmpty);
    expect(newSent, [
      {'type': 'signal', 'from': 'b', 'data': {'kind': 'ping'}},
    ]);
  });

  test('重连后旧连接离开不会踢掉新连接', () {
    final oldA = peer('a');
    hub.join('room-1', oldA);
    final newA = peer('a');
    hub.join('room-1', newA);

    hub.leave('room-1', 'a', only: oldA);
    expect(hub.peerIdsIn('room-1'), ['a']);

    hub.leave('room-1', 'a', only: newA);
    expect(hub.peerIdsIn('room-1'), isEmpty);
    expect(hub.roomCount, 0);
  });

  test('定向转发只投递给目标，目标不存在返回 0', () {
    hub.join('room-1', peer('a'));
    hub.join('room-1', peer('b'));
    inbox.clear();

    expect(hub.relay('room-1', 'a', 'b', {'kind': 'offer'}), 1);
    expect(inbox['b'], [
      {'type': 'signal', 'from': 'a', 'data': {'kind': 'offer'}},
    ]);
    expect(inbox['a'], isNull);

    expect(hub.relay('room-1', 'a', 'ghost', {'kind': 'offer'}), 0);
    expect(hub.relay('room-1', 'ghost', 'a', {'kind': 'offer'}), 0);
    expect(hub.relay('room-1', 'a', 'a', {'kind': 'offer'}), 0);
  });

  test('不带 to 的转发广播给房间内除自己外的所有人', () {
    final big = VoiceHub(maxPeersPerRoom: 3);
    final box = <String, List<Map<String, dynamic>>>{};
    VoicePeer p(String id) =>
        VoicePeer(id: id, send: (m) => box.putIfAbsent(id, () => []).add(m));

    big.join('r', p('a'));
    big.join('r', p('b'));
    big.join('r', p('c'));
    box.clear();

    expect(big.relay('r', 'a', null, {'kind': 'bye'}), 2);
    expect(box['b'], hasLength(1));
    expect(box['c'], hasLength(1));
    expect(box['a'], isNull);
  });

  test('离开房间通知其他成员并清理空房间', () {
    hub.join('room-1', peer('a'));
    hub.join('room-1', peer('b'));
    inbox.clear();

    hub.leave('room-1', 'a');
    expect(inbox['b'], [
      {'type': 'peer-left', 'peer': 'a'},
    ]);
    expect(hub.peerIdsIn('room-1'), ['b']);

    hub.leave('room-1', 'b');
    expect(hub.roomCount, 0);
  });

  test('不同房间互相隔离', () {
    hub.join('room-1', peer('a'));
    hub.join('room-2', peer('b'));

    expect(hub.relay('room-1', 'a', null, {'kind': 'offer'}), 0);
    expect(inbox['b'], isNull);
    expect(hub.peerIdsIn('room-2'), ['b']);
  });

  test('maxPeersPerRoom 必须为正数', () {
    expect(() => VoiceHub(maxPeersPerRoom: 0), throwsArgumentError);
  });
}
