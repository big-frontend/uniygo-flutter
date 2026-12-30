/// 语音服务地址配置。
///
/// 默认读编译期变量：
/// - `--dart-define=VOICE_SIGNAL_URL=wss://your-host`（未配置时回落本机
///   `ws://127.0.0.1:8080`，仅本机调试可用）
/// - `--dart-define=VOICE_SIGNAL_TOKEN=***`（与信令服务端 `VOICE_SIGNAL_TOKEN`
///   对齐，服务端未开启口令时留空）
class VoiceEndpoint {
  const VoiceEndpoint({required this.signalUrl, this.token});

  /// 信令 WebSocket 完整地址，路径一般以 `/voice/ws` 结尾。
  final Uri signalUrl;

  /// 可选接入口令，作为 `token` 查询参数带在连接地址上。
  final String? token;

  static const String _defineUrl = String.fromEnvironment(
    'VOICE_SIGNAL_URL',
    defaultValue: 'ws://127.0.0.1:8080',
  );
  static const String _defineToken = String.fromEnvironment(
    'VOICE_SIGNAL_TOKEN',
    defaultValue: '',
  );

  /// 从编译期环境构造（App 内默认用这个）。
  factory VoiceEndpoint.fromEnvironment() => VoiceEndpoint.fromBase(
    Uri.parse(_defineUrl),
    token: _defineToken.isEmpty ? null : _defineToken,
  );

  /// 由基础地址构造：`ws://host:port`、`wss://host`、`http://host`、
  /// `https://host` 均可；没有路径时自动补 `/voice/ws`，`http(s)` 自动
  /// 转成 `ws(s)`。
  factory VoiceEndpoint.fromBase(Uri base, {String? token}) {
    final scheme = switch (base.scheme) {
      'http' => 'ws',
      'https' => 'wss',
      'ws' || 'wss' => base.scheme,
      _ => throw ArgumentError.value(
        base,
        'base',
        '仅支持 ws / wss / http / https 地址',
      ),
    };
    final path = base.path.isEmpty || base.path == '/' ? '/voice/ws' : base.path;
    return VoiceEndpoint(
      signalUrl: base.replace(scheme: scheme, path: path),
      token: token,
    );
  }

  /// 某房间、某成员的完整信令 WebSocket 地址。
  Uri connectUri({required String room, required String peer}) =>
      signalUrl.replace(
        queryParameters: {
          ...signalUrl.queryParameters,
          'room': room,
          'peer': peer,
          if (token != null && token!.isNotEmpty) 'token': token!,
        },
      );
}
