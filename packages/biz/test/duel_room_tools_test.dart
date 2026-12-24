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
  testWidgets('横屏工具栏、关闭与发送避开右侧挖孔和系统手势', (t) async {
    await t.binding.setSurfaceSize(const Size(844, 390));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          selectProvider.overrideWith(_Select.new),
          duelBoardProvider.overrideWith(_Board.new),
          duelLogProvider.overrideWith(_Log.new),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(
                size: Size(844, 390),
                padding: EdgeInsets.only(right: 32),
                viewPadding: EdgeInsets.only(right: 32),
                systemGestureInsets: EdgeInsets.only(right: 40, bottom: 16),
              ),
              child: DuelRoomTools(
                scale: .75,
                playing: true,
                replay: false,
                duelist: true,
                onSettings: () {},
              ),
            ),
          ),
        ),
      ),
    );
    final chat = t.getCenter(find.byTooltip('聊天'));
    final settings = t.getCenter(find.byTooltip('设置'));
    expect(chat.dx, closeTo(settings.dx, .01));
    expect(chat.dy, greaterThan(settings.dy));
    for (final label in ['聊天', '发送', '关闭']) {
      if (label == '发送') {
        final drawer = find.byKey(const ValueKey('duel-tools-drawer'));
        final bounds = t.getRect(drawer);
        expect(bounds.width, closeTo(220, .01));
        expect(bounds.right, closeTo(792, .01));
        expect(bounds.top, closeTo(8, .01));
        expect(bounds.bottom, closeTo(364, .01));
        await t.tap(find.byTooltip('决斗日志'));
        await t.pumpAndSettle();
        expect(t.getRect(drawer), bounds);
        await t.tap(find.byTooltip('聊天'));
        await t.pumpAndSettle();
        // 模拟键盘弹出后 Scaffold 分配给工具层的剩余高度。
        await t.binding.setSurfaceSize(const Size(844, 180));
        await t.pumpAndSettle();
      }
      final target = find.byTooltip(label);
      expect(target.hitTestable(), findsOneWidget);
      final rect = t.getRect(target);
      expect(rect.right, lessThanOrEqualTo(844 - 52 + .01));
      expect(
        rect.bottom,
        lessThanOrEqualTo((label == '聊天' ? 390 : 180) - 26 + .01),
      );
      expect(rect.top, greaterThanOrEqualTo(8));
      if (label != '聊天') expect(rect.width, greaterThanOrEqualTo(44));
      if (label != '发送') {
        await t.tap(target);
        await t.pumpAndSettle();
      }
    }
    expect(find.byTooltip('聊天'), findsOneWidget);
  });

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
