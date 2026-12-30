/// 语音媒体层抽象：把 WebRTC 细节挡在控制器之外，便于单元测试替换。
library;

import 'voice_signaling.dart';

/// 单个远端成员的 P2P 媒体连接（通常对应一条 RTCPeerConnection）。
abstract interface class VoicePeerMedia {
  /// 本地 ICE 候选流：每条是 `{candidate, sdpMid, sdpMLineIndex}`，
  /// 由控制器通过信令发给对端。
  Stream<Map<String, dynamic>> get localCandidates;

  /// 创建本地 offer 并返回 SDP 文本（内部已 setLocalDescription）。
  Future<String> createOffer();

  /// 在已设置远端 offer 后创建应答 SDP 文本。
  Future<String> createAnswer();

  /// 设置远端描述。
  Future<void> setRemoteDescription(String sdp, {required bool isOffer});

  /// 追加远端 ICE 候选（字段同 [localCandidates] 的元素）。
  Future<void> addRemoteCandidate(Map<String, dynamic> candidate);

  /// 关闭并释放该连接。
  Future<void> dispose();
}

/// 本地麦克风与媒体连接工厂。
abstract interface class VoiceMediaEngine {
  /// 申请麦克风并按 ICE 配置初始化（一次通话只调用一次）。
  Future<void> open(List<VoiceIceServer> iceServers);

  /// 为某个远端成员新建一条媒体连接（此时本地音轨已可发送）。
  Future<VoicePeerMedia> createPeer(String remotePeerId);

  /// 静音 / 取消静音：只切换本地音轨 `enabled`，不断开连接。
  Future<void> setMuted(bool muted);

  /// 释放麦克风与全部媒体连接。
  Future<void> close();
}
