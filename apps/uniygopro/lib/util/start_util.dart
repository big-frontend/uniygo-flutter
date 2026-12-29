import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:biz/settings/ygo_settings_provider.dart';
import 'package:go_router/go_router.dart';
import '../config/route.dart';
import '../config/servers.dart';
import '../create_room/models/mode_models.dart';
import '../create_room/util/room_launch.dart';

Future<void> startDuelRoom(BuildContext context) async {
  final entry = ModeSelection.instance.current;
  if (!entry.enabled) return;
  if (entry.action == DuelModeAction.aiDuel) {
    await startAiDuel(context, ModeSelection.instance.configFor(entry));
  } else if (entry.action == DuelModeAction.freeRoom ||
      entry.action == DuelModeAction.friendRoom) {
    final settings = ProviderScope.containerOf(
      context,
      listen: false,
    ).read(ygoSettingsProvider);
    final env = entry.environment?.isClassic == true
        ? entry.environment!
        : entry.id.startsWith('friend-')
        ? communityEnvironment(settings.effectiveDuelServer)
        : entry.environment ?? DuelEnvironment.mycard;
    final mode = entry.id == 'friend-tag'
        ? 2
        : entry.id == 'friend-match'
        ? 1
        : 0;
    await createRoom(
      context,
      env: env,
      use1209: entry.id == 'friend-1209',
      config: ModeSelection.instance.configFor(entry).copyWith(mode: mode),
    );
  } else {
    context.push(Routes.createRoom);
  }
}
