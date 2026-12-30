/// 语音通话的 ICE 服务器配置。
///
/// 默认只用公共 STUN（免费、零配置，覆盖大部分家用宽带）；
/// 对称 NAT / 企业网络需要 TURN 兜底时，通过环境变量注入：
/// - `VOICE_TURN_URL`（如 `turn:turn.example.com:3478?transport=udp`，多个用逗号分隔）
/// - `VOICE_TURN_USERNAME`
/// - `VOICE_TURN_CREDENTIAL`
///
/// 免费 TURN 可选 Metered Open Relay（20GB/月）、ExpressTURN 或自建 coturn。
library;

const String defaultStunUrls =
    'stun:stun.l.google.com:19302,stun:stun.cloudflare.com:3478';

List<String> _splitUrls(String? raw) => (raw ?? '')
    .split(',')
    .map((e) => e.trim())
    .where((e) => e.isNotEmpty)
    .toList(growable: false);

/// 由环境变量构造 ICE 服务器数组（RTCConfiguration.iceServers 格式）。
List<Map<String, dynamic>> buildIceServers(Map<String, String> env) {
  final servers = <Map<String, dynamic>>[];
  final stunUrls = env.containsKey('VOICE_STUN_URLS')
      ? _splitUrls(env['VOICE_STUN_URLS'])
      : _splitUrls(defaultStunUrls);
  if (stunUrls.isNotEmpty) {
    servers.add({'urls': stunUrls});
  }
  final turnUrls = _splitUrls(env['VOICE_TURN_URL']);
  if (turnUrls.isNotEmpty) {
    servers.add({
      'urls': turnUrls,
      'username': env['VOICE_TURN_USERNAME'] ?? '',
      'credential': env['VOICE_TURN_CREDENTIAL'] ?? '',
    });
  }
  return servers;
}
