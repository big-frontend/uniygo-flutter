import 'package:biz/settings/ygo_settings_provider.dart';
import 'package:biz/ygo_sound_service.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uniygopro/create_room/free/free_tab.dart';
import 'package:uniygopro/create_room/friend/friend_tab.dart';
import 'package:uniygopro/create_room/models/mode_models.dart';
import 'package:uniygopro/create_room/widgets/mode_rail.dart';

void main() {
  Future<ProviderContainer> settings(String server) async {
    SharedPreferences.setMockInitialValues({'duel_settings.server': server});
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await container.read(ygoSettingsProvider.notifier).ensureLoaded();
    YgoSoundService.enabled = false;
    addTearDown(() => YgoSoundService.enabled = true);
    return container;
  }

  Widget host(ProviderContainer container, Widget child) =>
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(body: SizedBox(width: 844, height: 390, child: child)),
        ),
      );

  testWidgets('自由房间跟随服务器偏好；Web 隐藏 mercury233 并强制 Koishi', (tester) async {
    final container = await settings('mercury233');
    final previous = ModeSelection.instance.current;
    addTearDown(() => ModeSelection.instance.select(previous));
    ModeSelection.instance.select(DuelModes.freeEntries.last);
    await tester.pumpWidget(host(container, const FreeTab()));
    await tester.pump();
    final rail = tester.widget<FreeEnvRail>(find.byType(FreeEnvRail));
    if (kIsWeb) {
      expect(rail.selected, 0);
      expect(find.text('mercury233 环境'), findsNothing);
      expect(find.text('服务器默认'), findsOneWidget);
    } else {
      expect(rail.selected, 2);
      container
          .read(ygoSettingsProvider.notifier)
          .setDuelServer(DuelServerPreference.koishi);
      await tester.pump();
      expect(tester.widget<FreeEnvRail>(find.byType(FreeEnvRail)).selected, 0);
      expect(find.text('服务器默认'), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('好友房间读取 Koishi 设置并展示独立禁限卡表选项', (tester) async {
    final container = await settings('koishi');
    await tester.pumpWidget(host(container, const FriendTab()));
    await tester.pump();
    expect(find.text('Koishi · 邀请好友'), findsOneWidget);
    expect(find.text('服务器默认'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
