import 'dart:async';

import 'package:duelink/duelink.dart';
import 'package:flutter/widgets.dart';

/// 后台断线等待真正恢复前台；恢复后延迟交付的断线也只重试一次。
class LobbyResume {
  LobbyResume() {
    _listener = AppLifecycleListener(onStateChange: _changed);
  }

  late final AppLifecycleListener _listener;
  Completer<void>? _background;
  DateTime? _deadline;

  void _changed(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      _background ??= Completer<void>();
      _deadline = null;
    } else if (state == AppLifecycleState.resumed && _background != null) {
      _deadline = DateTime.now().add(const Duration(seconds: 3));
      _background!.complete();
      _background = null;
    }
  }

  Future<bool> shouldRecover(RoomStage stage, Uri? address) async {
    if (stage is! RoomDisconnected ||
        !(stage.lastStage is RoomInLobby ||
            stage.lastStage is RoomStartDuel ||
            stage.lastStage is RoomInDuel) ||
        !const {'ws', 'wss', 'tcp'}.contains(address?.scheme)) {
      return false;
    }
    while (_background != null) {
      await _background!.future;
    }
    return consume();
  }

  bool consume() {
    final eligible = _deadline?.isAfter(DateTime.now()) ?? false;
    _deadline = null;
    return eligible;
  }

  void dispose() {
    _listener.dispose();
    _deadline = null;
    _background?.complete();
    _background = null;
  }
}
