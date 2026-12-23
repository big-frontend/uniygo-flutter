import 'dart:async';

import 'package:duelink/duelink.dart';

import 'replay_playback.dart';

/// 离线回放用的假决斗服务：复用 [BaseDuelService] 的房间状态机与消息广播，
/// 但数据源来自 [ReplayPlayback] 而不是网络；所有客户端操作均无副作用。
class ReplayDuelService extends BaseDuelService {
  ReplayDuelService._(_ReplayConnection connection, this.playback)
    : super(connection);

  factory ReplayDuelService(ReplayPlayback playback) {
    final connection = _ReplayConnection(playback);
    playback.attach(connection.emit);
    return ReplayDuelService._(connection, playback);
  }

  final ReplayPlayback playback;
}

class _ReplayConnection implements DuelConnection {
  _ReplayConnection(this.playback);

  final ReplayPlayback playback;
  final _messages = StreamController<YgoStocMsg>.broadcast();
  final _state = StreamController<ConnectionState>.broadcast();
  bool _connected = false;

  @override
  Stream<YgoStocMsg> get messages => _messages.stream;

  @override
  Stream<ConnectionState> get state => _state.stream;

  @override
  Future<void> connect(Uri address) async {
    _connected = true;
    if (!_state.isClosed) _state.add(ConnectionConnected());
    // 等 BaseDuelService.connect 订阅 messages、且回放页首帧挂载后再开始
    // 投递录制消息，避免 MSG_START 在场地 GameWidget 尚未挂载时刷状态。
    Timer(const Duration(milliseconds: 64), () {
      if (_connected) playback.start();
    });
  }

  @override
  void send(YgoCtosMsg data) {
    // 回放期间所有操作只用于展示，不回包给任何服务器。
  }

  void emit(YgoStocMsg msg) {
    if (_connected && !_messages.isClosed) _messages.add(msg);
  }

  @override
  Future<void> disconnect() async {
    _connected = false;
    playback.stop();
    if (!_messages.isClosed) await _messages.close();
    if (!_state.isClosed) {
      _state.add(ConnectionDisconnected());
      await _state.close();
    }
  }
}
