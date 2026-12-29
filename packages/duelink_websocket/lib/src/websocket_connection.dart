import 'dart:async';
import 'package:applog/console.dart' as console;
import 'dart:typed_data';
import 'package:duelink/duelink.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'open_channel.dart' if (dart.library.io) 'open_channel_io.dart';

/// WebSocket 连接实现。
///
/// 工作在 [YgoCtosMsg] / [YgoStocMsg] 消息对象上，
/// 线格式由 duelink 的 [encodeCtos] / [decodeStocs] 负责。
class WebSocketConnection implements DuelConnection {
  WebSocketChannel? _channel;
  final _msgCtrl = StreamController<YgoStocMsg>.broadcast();
  final _stateController = StreamController<ConnectionState>.broadcast();
  ConnectionState _state = ConnectionDisconnected();

  @override
  Future<void> connect(Uri address) async {
    _state = ConnectionConnecting();
    _stateController.add(_state);
    final previous = _channel;
    WebSocketChannel? opening;
    try {
      console.log(
        'Connecting to ${address.scheme}://${address.host}:${address.port}',
      );
      final channel = openChannel(address);
      opening = _channel = channel;
      if (previous != null) unawaited(_close(previous));
      await channel.ready.timeout(const Duration(seconds: 10));
      if (!identical(channel, _channel)) throw StateError('连接已取消');
      _state = ConnectionConnected();
      _stateController.add(_state);
      channel.stream.listen(
        (data) {
          if (!identical(channel, _channel)) return;
          final bytes = data is List<int>
              ? Uint8List.fromList(data)
              : data as Uint8List;
          // 单批解码失败不应吞掉整批消息：逐包解码并记录失败，
          // 避免一条坏消息导致后续消息（如第二局 MSG_START）被静默丢弃。
          try {
            for (final s in decodeStocs(bytes)) {
              _msgCtrl.add(s);
            }
          } catch (e) {
            console.log('decodeStocs failed (${bytes.length} bytes): $e');
          }
        },
        onError: (e) {
          if (!identical(channel, _channel)) return;
          console.log('WebSocket error: $e');
          _state = ConnectionError(message: '$e');
          _stateController.add(_state);
        },
        onDone: () {
          if (!identical(channel, _channel)) return;
          console.log(
            'WebSocket connection closed: ${channel.closeCode} ${channel.closeReason ?? ''}',
          );
          _state = ConnectionDisconnected();
          _stateController.add(_state);
        },
      );
      // 与 TCP 实现同理：写端错误从 sink.done 上抛，不接住就是未捕获
      // 异常，连接状态也不会降级。
      unawaited(
        channel.sink.done.then(
          (_) {},
          onError: (Object error) {
            if (!identical(channel, _channel)) return;
            console.log('WebSocket sink done with error: $error');
            _state = ConnectionDisconnected();
            _stateController.add(_state);
          },
        ),
      );
    } catch (e) {
      if (opening != null) {
        if (!identical(_channel, opening)) rethrow;
        _channel = null;
        unawaited(_close(opening));
      }
      _state = ConnectionError(message: '$e');
      _stateController.add(_state);
      rethrow;
    }
  }

  @override
  void send(YgoCtosMsg msg) {
    if (_state is! ConnectionConnected || _channel == null) {
      console.log('Ignoring send while connection state is $_state: $msg');
      return;
    }
    try {
      _channel!.sink.add(encodeCtos(msg));
    } catch (e) {
      // 关闭/重置后的写入一律降级为断线，不进上层异常路径。
      console.log('Ignoring send on closed socket: $e');
      _state = ConnectionDisconnected();
      _stateController.add(_state);
    }
  }

  @override
  Stream<YgoStocMsg> get messages => _msgCtrl.stream;

  @override
  Future<void> disconnect() async {
    final channel = _channel;
    _channel = null;
    if (channel != null) await _close(channel);
    if (_channel != null) return;
    _state = ConnectionDisconnected();
    _stateController.add(_state);
  }

  Future<void> _close(WebSocketChannel channel) async {
    try {
      await channel.sink.close();
    } catch (e) {
      console.log('Ignoring websocket close error: $e');
    }
  }

  @override
  Stream<ConnectionState> get state => _stateController.stream;
}
