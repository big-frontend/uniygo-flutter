/// 语音信令房间中心（进程内、无持久化）。
///
/// 只做两件事：维护每个房间的成员表、在成员之间转发不透明的信号 JSON
/// （SDP / ICE 候选 / 挂断）。音频媒体不经过服务器：双方 WebRTC P2P 直连，
/// 只有 NAT 打洞失败时才走 TURN 中继。
library;

import 'dart:collection';

/// 一条已接入的语音信令连接。
class VoicePeer {
  VoicePeer({required this.id, required this.send});

  final String id;

  /// 向该连接发送一条 JSON 消息。
  final void Function(Map<String, dynamic> message) send;
}

/// 信令房间操作异常，[code] 直接回给客户端。
class VoiceHubException implements Exception {
  VoiceHubException(this.code);

  final String code;

  @override
  String toString() => 'VoiceHubException($code)';
}

/// 按房间分组的内存信令转发中心。
///
/// 协议（服务端 → 客户端，JSON 文本帧）：
/// - `{"type":"peers","self":"me","peers":["a"],"iceServers":[...]}` 加入成功
/// - `{"type":"peer-joined","peer":"x"}` 新成员加入
/// - `{"type":"peer-left","peer":"x"}` 成员离开
/// - `{"type":"signal","from":"x","data":{...}}` 转发的信号
/// - `{"type":"error","error":"room_full","fatal":true}` 加入失败
///
/// 客户端 → 服务端只接受 `{"type":"signal","to":"x","data":{...}}`
/// （`to` 缺省为广播）与 `{"type":"ping"}`。
class VoiceHub {
  VoiceHub({this.maxPeersPerRoom = 4}) {
    if (maxPeersPerRoom < 1) {
      throw ArgumentError.value(maxPeersPerRoom, 'maxPeersPerRoom');
    }
  }

  /// 单房间人数上限：1v1 双方 + 两名观战旁听。
  final int maxPeersPerRoom;

  final Map<String, LinkedHashMap<String, VoicePeer>> _rooms = {};

  /// 当前有成员的非空房间数。
  int get roomCount => _rooms.length;

  /// 房间内成员 id 列表（保序）。
  List<String> peerIdsIn(String room) =>
      _rooms[room]?.keys.toList(growable: false) ?? const [];

  /// 加入房间，返回加入前已在房间里的其他成员 id。
  ///
  /// - 同 [peerId] 重复加入视为重连：替换旧连接、不占新名额，也不广播加入；
  /// - 房间已满（且不是重连）抛出 [VoiceHubException] `room_full`；
  /// - 成功加入后向其他成员广播 `peer-joined`。
  List<String> join(String room, VoicePeer peer) {
    final peers = _rooms.putIfAbsent(room, LinkedHashMap<String, VoicePeer>.new);
    final existing = peers[peer.id];
    if (existing == null && peers.length >= maxPeersPerRoom) {
      throw VoiceHubException('room_full');
    }
    final others = peers.keys
        .where((id) => id != peer.id)
        .toList(growable: false);
    peers[peer.id] = peer;
    if (existing == null) {
      for (final other in peers.values) {
        if (other.id == peer.id) continue;
        other.send({'type': 'peer-joined', 'peer': peer.id});
      }
    }
    return others;
  }

  /// 离开房间：移除连接并通知其他成员 `peer-left`，空房间随之清理。
  ///
  /// [only] 用于重连场景：只有当前登记的仍是这条旧连接时才移除，避免旧连接
  /// 关闭时误踢掉同 id 的新连接。
  void leave(String room, String peerId, {VoicePeer? only}) {
    final peers = _rooms[room];
    if (peers == null) return;
    final current = peers[peerId];
    if (current == null) return;
    if (only != null && !identical(current, only)) return;
    peers.remove(peerId);
    if (peers.isEmpty) {
      _rooms.remove(room);
      return;
    }
    for (final other in peers.values) {
      other.send({'type': 'peer-left', 'peer': peerId});
    }
  }

  /// 转发信号：`to` 为 null/空串时广播给房间内除发送者外的所有人。
  ///
  /// 返回实际投递人数；发送者不在房间、目标不存在或目标是自己时返回 0。
  int relay(String room, String from, String? to, Map<String, dynamic> data) {
    final peers = _rooms[room];
    if (peers == null || !peers.containsKey(from)) return 0;
    if (to != null && to.isNotEmpty) {
      if (to == from) return 0;
      final target = peers[to];
      if (target == null) return 0;
      target.send({'type': 'signal', 'from': from, 'data': data});
      return 1;
    }
    var delivered = 0;
    for (final peer in peers.values) {
      if (peer.id == from) continue;
      peer.send({'type': 'signal', 'from': from, 'data': data});
      delivered++;
    }
    return delivered;
  }

  /// 清空所有房间（测试 / 优雅退出用）。
  void clear() => _rooms.clear();
}
