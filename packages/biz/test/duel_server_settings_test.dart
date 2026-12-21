import 'package:biz/settings/ygo_settings_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('原生保留服务器偏好，Web 始终解析为 Koishi', () {
    expect(
      DuelServerPreference.mercury233.effectiveFor(isWeb: false),
      DuelServerPreference.mercury233,
    );
    expect(
      DuelServerPreference.mercury233.effectiveFor(isWeb: true),
      DuelServerPreference.koishi,
    );
  });

  test('服务器切换持久化，重启恢复；未知值使用默认服务器', () async {
    SharedPreferences.setMockInitialValues({'duel_settings.server': 'unknown'});
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(ygoSettingsProvider.notifier);
    await notifier.ensureLoaded();
    expect(
      container.read(ygoSettingsProvider).duelServer,
      YgoSettingsState.defaults.duelServer,
    );
    notifier.setDuelServer(DuelServerPreference.koishi);
    await pumpEventQueue();
    final restarted = ProviderContainer();
    addTearDown(restarted.dispose);
    await restarted.read(ygoSettingsProvider.notifier).ensureLoaded();
    expect(
      restarted.read(ygoSettingsProvider).effectiveDuelServer,
      DuelServerPreference.koishi,
    );
  });
}
