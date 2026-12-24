import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/duel/field/duel_log_provider.dart';
import 'package:biz/duel/field/select_provider.dart';
import 'package:biz/duel/states/duel_board_state.dart';
import 'package:biz/duel/states/duel_log_state.dart';
import 'package:biz/duel/states/select_state.dart';
import 'package:biz/widgets/duel_tools/duel_room_tools.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Select extends SelectNotifier {
  @override
  SelectState build() => const SelectState();
}

class _Board extends DuelBoardNotifier {
  @override
  DuelBoardState build() => const DuelBoardState(mySeat: 0);
}

class _Log extends DuelLogNotifier {
  @override
  DuelLogState build() => const DuelLogState(
    entries: [
      DuelLogEntry(
        text: '抽了 1 张卡。',
        turn: 1,
        action: DuelAction.draw,
        name: '甲',
        player: 0,
      ),
      DuelLogEntry(
        text: '受到 800 点伤害。',
        turn: 1,
        action: DuelAction.lp,
        name: '乙',
        player: 1,
        amount: -800,
      ),
    ],
  );
}

void main() {
  for (final top in <double?>[null, 32]) {
    testWidgets('工具栏 $top 切换连锁、日志筛选、聊天草稿与设置', (t) async {
      await t.binding.setSurfaceSize(const Size(844, 390));
      addTearDown(() => t.binding.setSurfaceSize(null));
      var settings = false;
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            selectProvider.overrideWith(_Select.new),
            duelBoardProvider.overrideWith(_Board.new),
            duelLogProvider.overrideWith(_Log.new),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: DuelRoomTools(
                top: top,
                playing: true,
                replay: false,
                duelist: true,
                onSettings: () => settings = true,
              ),
            ),
          ),
        ),
      );
      Future<void> tap(Finder f) async {
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tap(find.byTooltip('设置'));
      expect(settings, isTrue);
      await tap(find.text('每次询问'));
      await tap(find.text('智能响应'));
      expect(find.text('智能响应'), findsOneWidget);
      await tap(find.byTooltip('聊天'));
      await t.enterText(find.byType(TextField), '回合结束');
      await tap(find.byTooltip('决斗日志'));
      expect(find.byType(TextField), findsNothing);
      expect(find.text('LP -800'), findsOneWidget);
      await tap(find.text('我方'));
      expect(find.text('LP -800'), findsNothing);
      expect(find.text('甲'), findsOneWidget);
      await tap(find.byTooltip('聊天'));
      expect(find.text('回合结束'), findsOneWidget);
    });
  }
}
