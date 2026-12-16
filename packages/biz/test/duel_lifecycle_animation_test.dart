import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:biz/duel/field/duel_status_provider.dart';
import 'package:biz/duel/states/duel_status_state.dart';

void main() {
  test('决斗生命周期动效信号由 duelStatusProvider 持有', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(duelStatusProvider.notifier);
    DuelStatusState read() => container.read(duelStatusProvider);

    notifier.handleTagSwap(1);
    expect(read().tagSwapTick, 1);
    expect(read().tagSwapPlayer, 1);

    notifier.handleMatchKill(2);
    expect(read().matchKillTick, 1);
    expect(read().matchKillValue, 2);
  });
}
