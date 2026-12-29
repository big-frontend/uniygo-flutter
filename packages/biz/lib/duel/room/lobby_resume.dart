import 'package:flutter/widgets.dart';

/// 只消费一次后台切换。系统可能在恢复后的第一帧才交付断线事件。
class LobbyResume {
  LobbyResume() {
    _listener = AppLifecycleListener(onStateChange: _changed);
  }
  late final AppLifecycleListener _listener;
  bool _background = false;
  DateTime? _deadline;

  void _changed(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden || state == AppLifecycleState.paused) {
      _background = true;
      _deadline = null;
    } else if (state == AppLifecycleState.resumed && _background) {
      _background = false;
      _deadline = DateTime.now().add(const Duration(seconds: 3));
    }
  }

  bool consume() {
    final eligible = _background || (_deadline?.isAfter(DateTime.now()) ?? false);
    _background = false;
    _deadline = null;
    return eligible;
  }

  void dispose() => _listener.dispose();
}
