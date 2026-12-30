/// flutter_webrtc 实现的语音媒体引擎：本地麦克风 + 多个 P2P 音频连接。
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'voice_media.dart';
import 'voice_signaling.dart';

/// 基于 `flutter_webrtc` 的 [VoiceMediaEngine]。
///
/// - 只采集音频（单声道 Opus，带回声消除 / 降噪 / 自动增益）；
/// - 每个远端成员一条 `RTCPeerConnection`，采用 Unified Plan；
/// - 远端音频轨由 flutter_webrtc 自动播放，无需 VideoRenderer。
class WebRtcVoiceMediaEngine implements VoiceMediaEngine {
  MediaStream? _localStream;
  List<VoiceIceServer> _iceServers = const [];
  final Set<_WebRtcPeerMedia> _peers = {};
  bool _muted = false;

  @override
  Future<void> open(List<VoiceIceServer> iceServers) async {
    if (!kIsWeb) {
      try {
        await WebRTC.initialize();
      } catch (e) {
        // 某些平台重复初始化或无需初始化，忽略并继续。
        debugPrint('WebRTC.initialize: $e');
      }
    }
    _iceServers = List<VoiceIceServer>.unmodifiable(iceServers);
    _localStream = await navigator.mediaDevices.getUserMedia({
      'audio': {
        'echoCancellation': true,
        'noiseSuppression': true,
        'autoGainControl': true,
      },
      'video': false,
    });
    for (final track in _localStream!.getAudioTracks()) {
      track.enabled = !_muted;
    }
    if (!kIsWeb) {
      try {
        // 决斗语音默认外放；iOS 上确保音频会话激活。
        await Helper.setSpeakerphoneOn(true);
      } catch (_) {
        // 桌面端不支持该调用，忽略。
      }
    }
  }

  @override
  Future<VoicePeerMedia> createPeer(String remotePeerId) async {
    final stream = _localStream;
    if (stream == null) {
      throw StateError('WebRtcVoiceMediaEngine.open() 尚未调用');
    }
    final pc = await createPeerConnection({
      'iceServers': _iceServers.map((e) => e.toJson()).toList(growable: false),
      'sdpSemantics': 'unified-plan',
      'bundlePolicy': 'max-bundle',
      'rtcpMuxPolicy': 'require',
    });
    final peer = _WebRtcPeerMedia(pc: pc, remotePeerId: remotePeerId);
    _peers.add(peer);
    final tracks = stream.getAudioTracks();
    if (tracks.isNotEmpty) {
      await pc.addTrack(tracks.first, stream);
    }
    return peer;
  }

  @override
  Future<void> setMuted(bool muted) async {
    _muted = muted;
    final tracks = _localStream?.getAudioTracks() ?? const [];
    for (final track in tracks) {
      track.enabled = !muted;
    }
  }

  @override
  Future<void> close() async {
    for (final peer in _peers.toList(growable: false)) {
      await peer.dispose();
    }
    _peers.clear();
    final stream = _localStream;
    _localStream = null;
    if (stream != null) {
      for (final track in stream.getTracks()) {
        try {
          await track.stop();
        } catch (_) {}
      }
      try {
        await stream.dispose();
      } catch (_) {}
    }
  }
}

class _WebRtcPeerMedia implements VoicePeerMedia {
  _WebRtcPeerMedia({required this.pc, required this.remotePeerId}) {
    pc.onIceCandidate = (candidate) {
      final value = candidate.candidate;
      if (value == null || value.isEmpty || _candidates.isClosed) return;
      _candidates.add({
        'candidate': value,
        'sdpMid': candidate.sdpMid,
        'sdpMLineIndex': candidate.sdpMLineIndex,
      });
    };
  }

  final RTCPeerConnection pc;
  final String remotePeerId;
  final StreamController<Map<String, dynamic>> _candidates =
      StreamController<Map<String, dynamic>>.broadcast();
  bool _disposed = false;

  @override
  Stream<Map<String, dynamic>> get localCandidates => _candidates.stream;

  @override
  Future<String> createOffer() async {
    final offer = await pc.createOffer(<String, dynamic>{
      'offerToReceiveAudio': true,
      'offerToReceiveVideo': false,
    });
    await pc.setLocalDescription(offer);
    return offer.sdp ?? '';
  }

  @override
  Future<String> createAnswer() async {
    final answer = await pc.createAnswer(<String, dynamic>{
      'offerToReceiveAudio': true,
      'offerToReceiveVideo': false,
    });
    await pc.setLocalDescription(answer);
    return answer.sdp ?? '';
  }

  @override
  Future<void> setRemoteDescription(String sdp, {required bool isOffer}) =>
      pc.setRemoteDescription(
        RTCSessionDescription(sdp, isOffer ? 'offer' : 'answer'),
      );

  @override
  Future<void> addRemoteCandidate(Map<String, dynamic> candidate) async {
    final value = candidate['candidate'];
    if (value is! String || value.isEmpty) return;
    final lineIndex = candidate['sdpMLineIndex'];
    await pc.addCandidate(
      RTCIceCandidate(
        value,
        candidate['sdpMid'] as String?,
        lineIndex is num ? lineIndex.toInt() : null,
      ),
    );
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    pc.onIceCandidate = null;
    try {
      await pc.close();
      await pc.dispose();
    } finally {
      if (!_candidates.isClosed) await _candidates.close();
    }
  }

  @override
  String toString() => 'WebRtcPeerMedia($remotePeerId)';
}
