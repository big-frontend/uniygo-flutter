import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/duel/states/duel_room_state.dart';
import 'package:biz/duel/chat/duel_chat_provider.dart';
import 'package:biz/duel/states/duel_chat_state.dart';
import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/duel/field/duel_log_provider.dart';
import 'package:biz/duel/field/select_provider.dart';
import 'package:biz/duel/states/duel_board_state.dart';
import 'package:biz/duel/states/duel_log_state.dart';
import 'package:biz/duel/states/select_state.dart';
import 'package:duel_room1/widgets/duel_tools/duel_room_tools.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Room extends DuelRoomNotifier {
  @override
  DuelRoomState build() => const DuelRoomState();
}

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

class _Chat extends DuelChatNotifier {
  final sent = <String>[];
  @override
  void sendChat(String text) => sent.add(text);

  void receive(String text) {
    state = DuelChatState(
      messages: [
        ...state.messages,
        ChatMessage(
          playerIndex: 0,
          name: '甲',
          message: text,
          time: DateTime.now(),
        ),
      ],
    );
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('弹幕与常驻记录互斥，切换时保留草稿', (t) async {
    final chat = _Chat();
    await t.pumpWidget(
      ProviderScope(
        overrides: [duelChatProvider.overrideWith(() => chat)],
        child: MaterialApp(
          home: Scaffold(
            body: DuelRoomTools(
              playing: false,
              replay: false,
              duelist: false,
              onSettings: () {},
            ),
          ),
        ),
      ),
    );
    chat.receive('历史');
    await t.pump();
    expect(find.text('甲：历史', findRichText: true), findsOneWidget);
    await t.tap(find.byTooltip('聊天'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '草稿');
    await t.tap(find.byTooltip('聊天'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('开启弹幕'));
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.textContaining('历史', findRichText: true), findsNothing);
    chat.receive('开始');
    chat.receive('结束');
    await t.pump();
    await t.pump(const Duration(seconds: 2));
    expect(find.byKey(const ValueKey('duel-danmaku')), findsOneWidget);
    expect(find.byKey(const ValueKey('duel-chat-history')), findsNothing);
    await t.tap(find.byTooltip('聊天'));
    await t.pumpAndSettle();
    expect(find.text('草稿'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('房间聊天'), findsNothing);
    expect(find.text('历史'), findsNothing);
    expect(t.testTextInput.isVisible, isTrue);
    await t.tap(find.byTooltip('发送'));
    await t.pumpAndSettle();
    expect(chat.sent, ['草稿']);
    expect(find.byType(TextField), findsNothing);
    await t.tap(find.byTooltip('聊天'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '继续');
    await t.tap(find.byTooltip('聊天'));
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    await t.tap(find.byTooltip('聊天'));
    await t.pumpAndSettle();
    expect(find.text('继续'), findsOneWidget);
    await t.tap(find.byTooltip('关闭弹幕'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('聊天'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('duel-chat-history')), findsOneWidget);
    expect(find.text('继续'), findsOneWidget);
    expect(find.text('甲：历史', findRichText: true), findsOneWidget);
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('聊天'));
    await t.pumpAndSettle();
    chat.receive('已关闭');
    await t.pump();
    expect(find.textContaining('已关闭', findRichText: true), findsOneWidget);
  });

  for (final size in const [
    Size(640, 320),
    Size(844, 390),
    Size(1180, 820),
    Size(1920, 1080),
  ]) {
    testWidgets('左侧常驻聊天按时间排列并可回看 $size', (t) async {
      await t.binding.setSurfaceSize(size);
      addTearDown(() => t.binding.setSurfaceSize(null));
      final chat = _Chat();
      await t.pumpWidget(
        ProviderScope(
          overrides: [duelChatProvider.overrideWith(() => chat)],
          child: MaterialApp(
            home: Scaffold(
              body: DuelRoomTools(
                playing: false,
                replay: false,
                duelist: false,
                onSettings: () {},
              ),
            ),
          ),
        ),
      );
      for (var i = 0; i < 50; i++) {
        chat.receive('消息$i');
      }
      await t.pumpAndSettle();
      final history = find.byKey(const ValueKey('duel-chat-history'));
      expect(t.getRect(history).right, lessThan(size.width * .26));
      Finder row(int i) => find.text('甲：消息$i', findRichText: true);
      expect(t.getCenter(row(48)).dy, lessThan(t.getCenter(row(49)).dy));
      await t.drag(history, Offset(0, size.height * 4));
      await t.pumpAndSettle();
      expect(row(0).hitTestable(), findsOneWidget);
    });
    testWidgets('连锁响应菜单避开底部确认栏 $size', (t) async {
      await t.binding.setSurfaceSize(size);
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            duelRoomProvider.overrideWith(_Room.new),
            selectProvider.overrideWith(_Select.new),
            duelBoardProvider.overrideWith(_Board.new),
            duelLogProvider.overrideWith(_Log.new),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: DuelRoomTools(
                playing: true,
                replay: false,
                duelist: true,
                onSettings: () {},
              ),
            ),
          ),
        ),
      );
      await t.tap(find.byTooltip('连锁响应'));
      await t.pumpAndSettle();
      final bounds = t.getRect(
        find.byKey(const ValueKey('chain-response-menu')),
      );
      expect(bounds.bottom, lessThanOrEqualTo(size.height * .75));
      expect(bounds.left, greaterThanOrEqualTo(0));
      expect(bounds.right, lessThanOrEqualTo(size.width));
      expect(find.text('不响应').hitTestable(), findsOneWidget);
      await t.tap(find.text('智能响应'));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('chain-response-menu')), findsNothing);
    });
  }
  testWidgets('横屏日志贴右侧，聊天输入框避开键盘', (t) async {
    await t.binding.setSurfaceSize(const Size(844, 390));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          duelRoomProvider.overrideWith(_Room.new),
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
    await t.tap(find.byTooltip('决斗日志'));
    await t.pumpAndSettle();
    final drawer = find.byKey(const ValueKey('duel-tools-drawer'));
    expect(t.getRect(drawer), const Rect.fromLTWH(624, 0, 220, 390));
    await t.tap(find.byTooltip('关闭'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('聊天'));
    await t.pumpAndSettle();
    await t.binding.setSurfaceSize(const Size(844, 180));
    await t.pumpAndSettle();
    expect(find.byTooltip('发送').hitTestable(), findsOneWidget);
    expect(t.getRect(find.byTooltip('发送')).bottom, lessThanOrEqualTo(180));
    expect(find.byTooltip('聊天'), findsOneWidget);
  });

  testWidgets('场地锚点：三组工具各自贴靠（设置右上 / 沟通贴轨道右侧并排 / 连锁托管贴棋盘右缘）', (t) async {
    await t.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => t.binding.setSurfaceSize(null));
    t.view.physicalSize = const Size(1280, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    const rail = Rect.fromLTWH(660, 200, 84, 272);
    const boardRight = 640.0;
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          duelRoomProvider.overrideWith(_Room.new),
          selectProvider.overrideWith(_Select.new),
          duelBoardProvider.overrideWith(_Board.new),
          duelLogProvider.overrideWith(_Log.new),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: DuelRoomTools(
              scale: 1.0,
              railRect: rail,
              boardRight: boardRight,
              playing: true,
              replay: false,
              duelist: true,
              onSettings: () {},
            ),
          ),
        ),
      ),
    );
    // 系统组：设置位于屏幕右上角。
    final settings = t.getRect(find.byTooltip('设置'));
    expect(settings.right, closeTo(1280 - 12, .01));
    expect(settings.top, closeTo(8, .01));
    for (final tip in ['观众数', '分享房间']) {
      final entry = find.byTooltip(tip).hitTestable();
      expect(t.getCenter(entry).dy, closeTo(settings.center.dy, 1));
    }
    // 沟通组沿轨道右侧竖排。
    final danmaku = t.getRect(find.byTooltip('开启弹幕').hitTestable());
    final logRect = t.getRect(find.byTooltip('决斗日志'));
    final chatRect = t.getRect(find.byTooltip('聊天'));
    expect(danmaku.bottom, closeTo(logRect.top, .01));
    expect(logRect.left, closeTo(rail.right + 6, .01));
    expect(chatRect.left, closeTo(logRect.left, .01));
    expect(chatRect.top, closeTo(logRect.bottom, .01));
    expect(chatRect.bottom, closeTo(rail.bottom, .01));
    // 连锁/托管组：紧靠棋盘右缘垂直排列、垂直居中于轨道。
    final chain = t.getRect(find.byTooltip('连锁响应'));
    final chainMulti = t.getRect(find.byTooltip('连锁多选：已关闭'));
    final autoPlay = t.getRect(find.byTooltip('自动托管 · 暂未开放'));
    // 连锁/托管组：贴靠棋盘右缘（r1 中轨道左缘更靠右时取轨道左缘）再让 6px，
    // 组宽 48、位于棋盘与轨道之间。
    final chainAnchor = boardRight > rail.left ? boardRight : rail.left;
    expect(chain.left, closeTo(chainAnchor - 6 - 48, .01));
    expect(chain.right, closeTo(chainAnchor - 6, .01));
    expect(chainMulti.left, closeTo(chain.left, .01));
    expect(autoPlay.left, closeTo(chain.left, .01));
    expect(chain.width, closeTo(48, .01));
    expect(chainMulti.top, closeTo(chain.bottom, .01));
    expect(autoPlay.top, closeTo(chainMulti.bottom, .01));
    expect((chain.top + autoPlay.bottom) / 2, closeTo(rail.center.dy, .01));
    // 点击聊天只打开输入框。
    await t.tap(find.byTooltip('聊天'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('duel-tools-drawer')), findsNothing);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('连锁工具组：连锁多选开关默认关闭，点击切换并持久化', (t) async {
    await t.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => t.binding.setSurfaceSize(null));
    t.view.physicalSize = const Size(1280, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          duelRoomProvider.overrideWith(_Room.new),
          selectProvider.overrideWith(_Select.new),
          duelBoardProvider.overrideWith(_Board.new),
          duelLogProvider.overrideWith(_Log.new),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: DuelRoomTools(
              scale: 1.0,
              railRect: const Rect.fromLTWH(900, 200, 84, 272),
              boardRight: 880.0,
              playing: true,
              replay: false,
              duelist: true,
              onSettings: () {},
            ),
          ),
        ),
      ),
    );
    expect(find.byTooltip('连锁多选：已关闭'), findsOneWidget);
    await t.tap(find.byTooltip('连锁多选：已关闭'));
    await t.pump();
    expect(find.byTooltip('连锁多选：已开启'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('duel_settings.chain_multi_select'), isTrue);
  });

  testWidgets('轨道贴近右缘：沟通组保持竖排并夹取到屏幕内', (t) async {
    await t.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => t.binding.setSurfaceSize(null));
    t.view.physicalSize = const Size(1280, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    // 轨道右缘几乎贴到屏幕右缘：右侧剩余空间不足以并排，旧逻辑会退化为竖排。
    const rail = Rect.fromLTWH(1180, 200, 84, 272);
    const boardRight = 1160.0;
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          duelRoomProvider.overrideWith(_Room.new),
          selectProvider.overrideWith(_Select.new),
          duelBoardProvider.overrideWith(_Board.new),
          duelLogProvider.overrideWith(_Log.new),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: DuelRoomTools(
              scale: 1.0,
              railRect: rail,
              boardRight: boardRight,
              playing: true,
              replay: false,
              duelist: true,
              onSettings: () {},
            ),
          ),
        ),
      ),
    );
    final logRect = t.getRect(find.byTooltip('决斗日志'));
    final chatRect = t.getRect(find.byTooltip('聊天'));
    // 水平并排：聊天在日志右侧、同一高度。
    expect(chatRect.left, closeTo(logRect.left, .01));
    expect(chatRect.top, closeTo(logRect.bottom, .01));
    // 夹取到屏幕内，不溢出右缘。
    expect(chatRect.right, lessThanOrEqualTo(1280 - 12 + .01));
  });

  testWidgets('缩放与窄屏：工具组按屏幕像素锚点落到设计坐标', (t) async {
    await t.binding.setSurfaceSize(const Size(1180, 820));
    addTearDown(() => t.binding.setSurfaceSize(null));
    t.view.physicalSize = const Size(1180, 820);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    const s = 0.75;
    const rail = Rect.fromLTWH(805, 400, 84, 272);
    const boardRight = 780.0;
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          duelRoomProvider.overrideWith(_Room.new),
          selectProvider.overrideWith(_Select.new),
          duelBoardProvider.overrideWith(_Board.new),
          duelLogProvider.overrideWith(_Log.new),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: DuelRoomTools(
              scale: s,
              railRect: rail,
              boardRight: boardRight,
              playing: true,
              replay: false,
              duelist: true,
              onSettings: () {},
            ),
          ),
        ),
      ),
    );
    final logRect = t.getRect(find.byTooltip('决斗日志'));
    final chatRect = t.getRect(find.byTooltip('聊天'));
    // railRect/boardRight 是外层逻辑像素；工具内容在 scale(s) 下设计坐标，
    // 实际屏幕坐标 = 设计坐标 * s。
    final designRailLeft = rail.left / s;
    final designRailRight = rail.right / s;
    final designBoardRight = boardRight / s;
    expect(logRect.left, closeTo((designRailRight + 6) * s, 1.5));
    expect(chatRect.left, closeTo(logRect.left, .01));
    expect(chatRect.top, closeTo(logRect.bottom, .01));
    final chain = t.getRect(find.byTooltip('连锁响应'));
    final chainAnchor = designBoardRight > designRailLeft
        ? designBoardRight
        : designRailLeft;
    expect(chain.left, closeTo((chainAnchor - 6 - 48) * s, 1.5));
  });

  for (final top in <double?>[null, 32]) {
    testWidgets('工具栏 $top 切换连锁、日志筛选、聊天草稿与设置', (t) async {
      await t.binding.setSurfaceSize(const Size(844, 390));
      addTearDown(() => t.binding.setSurfaceSize(null));
      var settings = false;
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            duelRoomProvider.overrideWith(_Room.new),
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
