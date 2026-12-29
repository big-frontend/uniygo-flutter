import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/duel/states/duel_room_state.dart';
import 'package:duel_room3/field/field_interaction.dart';
import 'package:duel_room3/field/widgets/field_chrome.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Input extends Fake implements FieldInteraction {}

void main() {
  testWidgets('场地观众和分享与设置同排，点击分享打开房间邀请', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          duelRoomProvider.overrideWithValue(
            const DuelRoomState(roomId: '462890', observerCount: 3),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 176,
                height: 44,
                child: FieldTools(
                  input: _Input(),
                  panel: FieldPanel.closed,
                  compact: false,
                  duelist: true,
                  camera: null,
                  effects: false,
                  onTool: (_) {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final settings = tester.getCenter(find.byTooltip('设置'));
    for (final tip in ['观众数', '分享房间']) {
      expect(
        tester.getCenter(find.byTooltip(tip).hitTestable()).dy,
        closeTo(settings.dy, 1),
      );
    }
    await tester.tap(find.byTooltip('分享房间'));
    await tester.pumpAndSettle();
    expect(find.text('462890'), findsOneWidget);
  });
}
