import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/duel/states/duel_room_state.dart';
import 'package:biz/settings/ygo_settings_provider.dart';
import 'package:biz/widgets/duel_recording_toggle.dart';
import 'package:duelink/duelink.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Room extends DuelRoomNotifier {
  _Room(this.type);
  final PlayerType type;
  @override
  DuelRoomState build() => DuelRoomState(selfType: type);
}

void main() {
  for (final type in PlayerType.values) {
    testWidgets('准备房录制选项仅参赛者可见：$type', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(
        ProviderScope(
          overrides: [duelRoomProvider.overrideWith(() => _Room(type))],
          child: const MaterialApp(home: Scaffold(body: DuelRecordingToggle())),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('record-duel-switch')),
        type.isDuelist ? findsOneWidget : findsNothing,
      );
      if (type.isDuelist) {
        await tester.tap(find.byKey(const ValueKey('record-duel-switch')));
        await tester.pumpAndSettle();
        final restored = ProviderContainer();
        await restored.read(ygoSettingsProvider.notifier).ensureLoaded();
        expect(restored.read(ygoSettingsProvider).recordDuels, isFalse);
        restored.dispose();
      }
    });
  }
}
