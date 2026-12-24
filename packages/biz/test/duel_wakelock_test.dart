import 'package:biz/duel/room/duel_wakelock.dart';
import 'package:duelink/duelink.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:wakelock_plus_platform_interface/wakelock_plus_platform_interface.dart';

class _Lock extends WakelockPlusPlatformInterface {
  final calls = <bool>[];

  @override
  Future<void> toggle({required bool enable}) async => calls.add(enable);
}

void main() {
  testWidgets('对局前台常亮，后台、结算和退房释放', (tester) async {
    final original = wakelockPlusPlatformInstance;
    addTearDown(() => wakelockPlusPlatformInstance = original);
    final lock = _Lock();
    wakelockPlusPlatformInstance = lock;
    Future<void> show(RoomStage stage) async {
      await tester.pumpWidget(
        ProviderScope(
          child: Consumer(
            builder: (context, ref, _) {
              watchDuelWakelock(ref, stage);
              return const SizedBox();
            },
          ),
        ),
      );
      await tester.pump();
    }

    await show(const RoomJoined());
    expect(lock.calls, isEmpty);
    await show(const RoomStartDuel());
    await show(const RoomInDuel(isFirstTurn: true));
    expect(lock.calls, [true]);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(lock.calls.last, false);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(lock.calls.last, true);
    await show(const RoomDuelEnded());
    expect(lock.calls.last, false);
    await show(const RoomStartDuel());
    expect(lock.calls.last, true);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(lock.calls.last, false);
  });
}
