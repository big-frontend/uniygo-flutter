/// 语音通话控制器：信令房间生命周期、offer/answer 协商、静音与清理。
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'voice_endpoint.dart';
import 'voice_media.dart';
import 'voice_signaling.dart';

/// 通话状态。
enum VoiceCallState {
  /// 未加入语音。
  idle,

  /// 正在连接信令 / 申请麦克风。
  joining,

  /// 已进入语音房间（等待或正在与对端建立 P2P 音频）。
  connected,

  /// 连接或媒体失败，[VoiceCallController.error] 有原因。
  failed,
}

/// 一次语音通话的控制器（`ChangeNotifier`，与 UI 框架无关）。
///
/// 协商流程（避免双方同时 offer 的 glare）：
/// 1. [join] 连上信令后服务端下发 `peers`（已有成员 + ICE 配置）；
/// 2. 新加入者对列表里每个已有成员发起 offer；已有成员只等待并应答；
/// 3. 双方通过信令交换 answer 与 ICE 候选，音轨在 P2P 连接上直连；
/// 4. [toggleMute] 静音，[leave] 广播 `bye` 并释放所有资源。
class VoiceCallController extends ChangeNotifier {
  VoiceCallController({
    required this.endpoint,
    required this.engine,
    VoiceSignalingSocket Function(Uri uri)? socketFactory,
  }) : _socketFactory = socketFactory ?? WebSocketVoiceSignalingSocket.new;

  final VoiceEndpoint endpoint;
  final VoiceMediaEngine engine;
  final VoiceSignalingSocket Function(Uri uri) _socketFactory;

  VoiceCallState _state = VoiceCallState.idle;
  bool _muted = false;
  String? _error;
  String? _room;
  String? _selfId;
  VoiceSignalingSocket? _socket;
  StreamSubscription<String>? _sub;
  bool _engineOpen = false;
  bool _closing = false;
  bool _disposed = false;

  final Map<String, VoicePeerMedia> _peers = {};
  final Map<String, StreamSubscription<Map<String, dynamic>>> _candidateSubs =
      {};
  final Map<String, List<Map<String, dynamic>>> _pendingCandidates = {};
  final Set<String> _remoteReady = {};
  final Map<String, Future<void>> _queues = {};

  VoiceCallState get state => _state;
  bool get muted => _muted;

  /// 最近一次失败原因（中文，可直接展示）。
  String? get error => _error;

  String? get roomId => _room;
  String? get selfId => _selfId;

  /// 是否处于语音房间中（joining / connected）。
  bool get inCall =>
      _state == VoiceCallState.joining || _state == VoiceCallState.connected;

  /// 已建立（或正在建立）媒体连接的远端成员 id。
  List<String> get peerIds => _peers.keys.toList(growable: false);

  /// 加入 [room] 语音房间，[peerId] 是本端在房间内的唯一标识。
  Future<void> join({required String room, required String peerId}) async {
    if (_disposed) return;
    if (inCall) await leave();
    _closing = false;
    _room = room;
    _selfId = peerId;
    _error = null;
    _setState(VoiceCallState.joining);
    try {
      final socket = _socketFactory(
        endpoint.connectUri(room: room, peer: peerId),
      );
      _socket = socket;
      _sub = socket.messages.listen(
        _onRawMessage,
        onError: (Object e) => _fail('信令连接异常：$e'),
        onDone: _onSocketDone,
      );
    } catch (e) {
      _fail('无法连接语音信令服务：$e');
    }
  }

  /// 静音 / 取消静音；仅切换本地音轨 `enabled`，不断开连接。
  Future<void> toggleMute() async {
    if (!inCall) return;
    _muted = !_muted;
    await engine.setMuted(_muted);
    _notify();
  }

  /// 退出语音：通知对端挂断并释放麦克风与连接（幂等）。
  Future<void> leave() async {
    if (_disposed) return;
    await _teardown(notifyPeer: true);
    _setState(VoiceCallState.idle);
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_teardown(notifyPeer: true));
    super.dispose();
  }

  // ---------------------------------------------------------------------
  // 信令
  // ---------------------------------------------------------------------

  void _onRawMessage(String raw) {
    final message = VoiceSignalMessage.tryParse(raw);
    if (message == null) return;
    unawaited(_handleMessage(message));
  }

  Future<void> _handleMessage(VoiceSignalMessage message) async {
    switch (message.type) {
      case 'peers':
        try {
          await _openEngine(message.iceServers);
        } catch (e) {
          _fail('无法打开麦克风：$e');
          return;
        }
        if (!inCall) return;
        _setState(VoiceCallState.connected);
        // 新加入者负责向房间内已有成员逐个发起 offer。
        for (final peerId in message.peers) {
          unawaited(_startOffer(peerId));
        }
      case 'signal':
        final from = message.from;
        final data = message.data;
        if (from == null || data == null) return;
        await _enqueue(from, () => _handleSignal(from, data));
      case 'peer-left':
        final peerId = message.peer;
        if (peerId != null) await _dropPeer(peerId);
      case 'error':
        if (message.fatal) _fail(_describeError(message.error));
      default:
        // peer-joined / pong 无需处理：新成员加入后会主动向本端发 offer。
        break;
    }
  }

  Future<void> _handleSignal(String from, Map<String, dynamic> data) async {
    switch (data['kind']) {
      case 'offer':
        final sdp = data['sdp'];
        if (sdp is! String) return;
        final media = await _ensurePeer(from);
        await media.setRemoteDescription(sdp, isOffer: true);
        _remoteReady.add(from);
        await _flushCandidates(from, media);
        final answer = await media.createAnswer();
        _sendSignal(from, {'kind': 'answer', 'sdp': answer});
      case 'answer':
        final sdp = data['sdp'];
        if (sdp is! String) return;
        final media = _peers[from];
        if (media == null) return;
        await media.setRemoteDescription(sdp, isOffer: false);
        _remoteReady.add(from);
        await _flushCandidates(from, media);
      case 'candidate':
        final media = _peers[from];
        if (media == null || !_remoteReady.contains(from)) {
          _pendingCandidates
              .putIfAbsent(from, () => <Map<String, dynamic>>[])
              .add(data);
          return;
        }
        await media.addRemoteCandidate(data);
      case 'bye':
        await _dropPeer(from);
      default:
        break;
    }
  }

  Future<void> _startOffer(String peerId) => _enqueue(peerId, () async {
    final media = await _ensurePeer(peerId);
    final offer = await media.createOffer();
    _sendSignal(peerId, {'kind': 'offer', 'sdp': offer});
  });

  Future<VoicePeerMedia> _ensurePeer(String peerId) async {
    final existing = _peers[peerId];
    if (existing != null) return existing;
    final media = await engine.createPeer(peerId);
    _peers[peerId] = media;
    _candidateSubs[peerId] = media.localCandidates.listen((candidate) {
      _sendSignal(peerId, {'kind': 'candidate', ...candidate});
    });
    _notify();
    return media;
  }

  Future<void> _flushCandidates(String peerId, VoicePeerMedia media) async {
    final queued = _pendingCandidates.remove(peerId);
    if (queued == null || queued.isEmpty) return;
    for (final candidate in queued) {
      await media.addRemoteCandidate(candidate);
    }
  }

  Future<void> _dropPeer(String peerId) async {
    _remoteReady.remove(peerId);
    _pendingCandidates.remove(peerId);
    await _candidateSubs.remove(peerId)?.cancel();
    final media = _peers.remove(peerId);
    if (media == null) return;
    try {
      await media.dispose();
    } catch (_) {
      // 释放失败不影响退出流程。
    }
    _notify();
  }

  /// 同一远端成员的信令按到达顺序串行处理，避免 offer/answer 与候选乱序。
  Future<void> _enqueue(String peerId, Future<void> Function() task) {
    final previous = _queues[peerId] ?? Future<void>.value();
    late final Future<void> next;
    next = previous.then((_) => task()).catchError((Object e) {
      if (identical(_queues[peerId], next)) _queues.remove(peerId);
      if (!_disposed && inCall) _fail('语音连接失败：$e');
    });
    _queues[peerId] = next;
    return next;
  }

  void _sendSignal(String peerId, Map<String, dynamic> data) {
    final socket = _socket;
    if (socket == null || _closing) return;
    try {
      socket.send(
        jsonEncode({'type': 'signal', 'to': peerId, 'data': data}),
      );
    } catch (_) {
      // 信令已断开时由 onDone/onError 收尾。
    }
  }

  void _onSocketDone() {
    if (_closing || _disposed) return;
    if (inCall) _fail('语音信令连接已断开');
  }

  // ---------------------------------------------------------------------
  // 引擎与状态
  // ---------------------------------------------------------------------

  Future<void> _openEngine(List<VoiceIceServer> iceServers) async {
    if (_engineOpen) return;
    await engine.open(iceServers);
    _engineOpen = true;
    if (_muted) await engine.setMuted(true);
  }

  Future<void> _teardown({required bool notifyPeer}) async {
    if (_closing) return;
    _closing = true;

    final peers = _peers.keys.toList(growable: false);
    if (notifyPeer) {
      for (final peerId in peers) {
        _sendSignal(peerId, {'kind': 'bye'});
      }
    }

    final sub = _sub;
    _sub = null;
    await sub?.cancel();
    final socket = _socket;
    _socket = null;
    await socket?.close();

    for (final candidateSub in _candidateSubs.values) {
      await candidateSub.cancel();
    }
    _candidateSubs.clear();
    for (final peerId in peers) {
      try {
        await _peers[peerId]?.dispose();
      } catch (_) {}
    }
    _peers.clear();
    _pendingCandidates.clear();
    _remoteReady.clear();
    _queues.clear();

    if (_engineOpen) {
      _engineOpen = false;
      try {
        await engine.close();
      } catch (_) {}
    }
    _closing = false;
  }

  void _fail(String message) {
    _error = message;
    final wasActive = inCall;
    _setState(VoiceCallState.failed);
    if (wasActive) {
      // 失败后释放远端连接与麦克风，但保留 _error 供界面展示。
      unawaited(_releaseAfterFailure());
    }
  }

  Future<void> _releaseAfterFailure() async {
    await _teardown(notifyPeer: true);
  }

  void _setState(VoiceCallState next) {
    _state = next;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  static String _describeError(String? code) {
    return switch (code) {
      'room_full' => '语音房间人数已满',
      'invalid_token' => '语音服务口令不正确',
      'peer_not_found' => '对方已离开语音房间',
      _ => '语音服务错误：${code ?? 'unknown'}',
    };
  }
}
