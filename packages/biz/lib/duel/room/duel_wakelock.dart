import 'package:duelink/duelink.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// 仅在实际对局期间订阅，离场或房间销毁后自动释放。
void watchDuelWakelock(WidgetRef ref, RoomStage stage) {
  if (stage is RoomStartDuel ||
      stage is RoomSelectingHand ||
      stage is RoomHandResult ||
      stage is RoomSelectingTurn ||
      stage is RoomInDuel) {
    ref.watch(_duelWakelock);
  }
}

final _duelWakelock = Provider.autoDispose<void>((ref) {
  bool active = false;
  void sync(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    if (active == resumed) return;
    active = resumed;
    _toggle(active);
  }

  final listener = AppLifecycleListener(onStateChange: sync);
  sync(WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed);
  ref.onDispose(() {
    listener.dispose();
    if (active) _toggle(false);
  });
});

// 串行处理，避免后台切换或快速退房时较慢的开启请求最后完成。
Future<void> _pending = Future.value();

void _toggle(bool enable) {
  _pending = _pending.then((_) async {
    try {
      await WakelockPlus.toggle(enable: enable);
    } catch (error) {
      debugPrint('Duel wakelock ($enable): $error');
    }
  });
}
