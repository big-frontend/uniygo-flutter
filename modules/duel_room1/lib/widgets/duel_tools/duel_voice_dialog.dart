import 'dart:math';

import 'package:flutter/material.dart';
import 'package:voice_chat/voice_chat.dart';

import 'tools_theme.dart';

/// 打开决斗语音面板：加入后与同一决斗房间号的其他玩家建立 P2P 语音。
///
/// 语音信令地址由编译期变量 `VOICE_SIGNAL_URL` 指定（见 [VoiceEndpoint]），
/// 未配置时默认连本机 `ws://127.0.0.1:8080` 仅用于调试。
Future<void> showDuelVoiceDialog(
  BuildContext context, {
  required String roomId,
}) => showDialog<void>(
  context: context,
  builder: (_) => DuelVoiceDialog(roomId: roomId),
);

class DuelVoiceDialog extends StatefulWidget {
  const DuelVoiceDialog({super.key, required this.roomId});

  final String roomId;

  @override
  State<DuelVoiceDialog> createState() => _DuelVoiceDialogState();
}

class _DuelVoiceDialogState extends State<DuelVoiceDialog> {
  late final VoiceCallController _call;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _call = VoiceCallController(
      endpoint: VoiceEndpoint.fromEnvironment(),
      engine: WebRtcVoiceMediaEngine(),
    )..addListener(_onCallChanged);
  }

  void _onCallChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _call.removeListener(_onCallChanged);
    _call.dispose();
    super.dispose();
  }

  /// 每次加入生成新的成员 id：同 id 重连会顶掉旧连接，随机 id 避免误踢。
  String _newPeerId() {
    final random = Random();
    return 'v${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
        '${random.nextInt(1 << 24).toRadixString(36)}';
  }

  Future<void> _toggleCall() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (_call.inCall) {
        await _call.leave();
      } else {
        await _call.join(room: widget.roomId.trim(), peerId: _newPeerId());
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _close() async {
    await _call.leave();
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  String get _status => switch (_call.state) {
    VoiceCallState.idle => '加入后可与同房间玩家实时语音（P2P 直连，服务端只转发信令）。',
    VoiceCallState.joining => '正在连接语音服务并申请麦克风…',
    VoiceCallState.connected => _call.peerIds.isEmpty
        ? '已加入语音房间，等待对方加入（房间 ${widget.roomId}）'
        : '正在与 ${_call.peerIds.length} 人语音通话',
    VoiceCallState.failed => _call.error ?? '语音连接失败',
  };

  @override
  Widget build(BuildContext context) {
    final inCall = _call.inCall;
    final failed = _call.state == VoiceCallState.failed;
    return AlertDialog(
      backgroundColor: const Color(0xFF202933),
      title: const Row(
        children: [
          Icon(Icons.mic_none, size: 20, color: ToolsTheme.gold),
          SizedBox(width: 8),
          Text(
            '决斗语音',
            style: TextStyle(color: ToolsTheme.ivory, fontSize: 16),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 320),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _status,
              style: TextStyle(
                color: failed ? ToolsTheme.rose : ToolsTheme.ivory,
                height: 1.5,
              ),
            ),
            if (inCall) ...[
              const SizedBox(height: 12),
              Text(
                _call.muted ? '麦克风已静音' : '麦克风开启',
                style: const TextStyle(
                  color: ToolsTheme.textSecondary,
                  fontSize: 12,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (inCall)
          TextButton(
            onPressed: _busy ? null : () => _call.toggleMute(),
            child: Text(
              _call.muted ? '取消静音' : '静音',
              style: const TextStyle(color: ToolsTheme.ivory),
            ),
          ),
        TextButton(
          onPressed: _busy ? null : _toggleCall,
          child: Text(
            inCall ? '退出语音' : (failed ? '重试' : '加入语音'),
            style: TextStyle(color: inCall ? ToolsTheme.rose : ToolsTheme.aqua),
          ),
        ),
        TextButton(
          onPressed: _close,
          child: const Text(
            '关闭',
            style: TextStyle(color: ToolsTheme.textSecondary),
          ),
        ),
      ],
    );
  }
}
