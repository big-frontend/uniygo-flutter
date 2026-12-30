/// 决斗实时语音（免费方案）：WebRTC P2P 音频直连 + 自建 Dart Frog 信令。
///
/// 媒体不经过服务器（NAT 打洞失败时才走 TURN 中继），信令只转发
/// SDP / ICE 候选，因此服务端零媒体成本。
library;

export 'src/voice_call_controller.dart';
export 'src/voice_endpoint.dart';
export 'src/voice_media.dart';
export 'src/voice_signaling.dart';
export 'src/webrtc_voice_media.dart';
