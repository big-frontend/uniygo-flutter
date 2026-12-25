/// 结算页的 widget 测试。
///
/// 覆盖 room1 → room3 对齐的结算展示：
/// - 胜利/失败标题、双方玩家名、双方 LP、结束原因文案；
/// - 观战者/平局的中性文案差异；
/// - 换备阶段按钮变「进入换备阶段」且点击后同一结果实例不再展示；
/// - 结算页等待结果时保留状态提示。
library;

import 'package:biz/duel/field/duel_status_provider.dart';
import 'package:biz/duel/field/duel_lp_provider.dart';
import 'package:biz/duel/states/duel_status_state.dart';
import 'package:biz/duel/field/duel_log_provider.dart';
import 'package:biz/duel/states/duel_log_state.dart';
import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/duel/states/duel_room_state.dart';
import 'package:duelink/duelink.dart';
import 'package:duel_room3/end/duel_end_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// 用固定状态分别 override 子 provider，避免实例化真实 notifier 的
  /// 服务依赖；结算页只读 hud（duelResult / turnCount / startLp）、
  /// log（战报）与房间状态（selfType / stage）。
  Future<void> pumpWith(
    WidgetTester tester, {
    required Map<String, Object?>? result,
    DuelRoomState room = const DuelRoomState(),
    int turnCount = 0,
    List<String> duelLogs = const [],
    int startLp = 8000,
  }) async {
    final container = ProviderContainer(
      overrides: [
        duelStatusProvider.overrideWithValue(
          DuelStatusState(duelResult: result, turnCount: turnCount),
        ),
        duelLpProvider.overrideWithValue(DuelLpState(startLp: startLp)),
        duelLogProvider.overrideWithValue(DuelLogState(logs: duelLogs)),
        duelRoomProvider.overrideWithValue(room),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: DuelEndPage()),
      ),
    );
    await tester.pump();
  }

  Map<String, Object?> winResult() => const {
    'didWin': true,
    'winPlayer': 0,
    'reason': 0x01,
    'selfName': '玩家A',
    'opponentName': '玩家B',
    'selfLp': 8000,
    'opponentLp': 0,
  };

  testWidgets('决斗者胜利：标题/双方名/LP/结束原因/返回首页', (tester) async {
    await pumpWith(
      tester,
      result: winResult(),
      room: const DuelRoomState(
        selfType: PlayerType.player1,
        stage: RoomDuelEnded(),
      ),
    );

    expect(find.text('胜利'), findsOneWidget);
    expect(find.text('你赢下了这场决斗'), findsOneWidget);
    expect(find.textContaining('玩家A'), findsWidgets);
    expect(find.textContaining('玩家B'), findsWidgets);
    expect(find.text('LP 8000'), findsOneWidget);
    expect(find.text('LP 0'), findsOneWidget);
    expect(find.text('结束原因 · LP 归零'), findsOneWidget);
    expect(find.text('返回大厅'), findsOneWidget);
    expect(find.text('看回放'), findsOneWidget);
    expect(find.text('再战一局'), findsOneWidget);
    expect(find.byKey(const Key('duel-end-design-canvas')), findsOneWidget);
    expect(find.byKey(const Key('lp-step-chart')), findsOneWidget);
  });

  testWidgets('结算页跨断点保留换备操作及战报', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpWith(
      tester,
      result: winResult(),
      room: const DuelRoomState(
        selfType: PlayerType.player1,
        stage: RoomSideDecking(),
      ),
    );
    for (final size in const [
      Size(640, 360),
      Size(480, 320),
      Size(1280, 800),
      Size(756, 278),
      Size(568, 320),
      Size(844, 390),
      Size(1024, 768),
      Size(1920, 1080),
    ]) {
      tester.view.physicalSize = size;
      await tester.pump();
      expect(tester.takeException(), isNull, reason: '$size');
      expect(find.text('进入换备阶段').hitTestable(), findsOneWidget);
      expect(find.byKey(const Key('lp-step-chart')), findsOneWidget);
    }
  });

  testWidgets('决斗者失败：失败标题与落败文案', (tester) async {
    await pumpWith(
      tester,
      result: const {
        'didWin': false,
        'winPlayer': 1,
        'reason': 0x00,
        'selfName': '玩家A',
        'opponentName': '玩家B',
        'selfLp': 0,
        'opponentLp': 8000,
      },
      room: const DuelRoomState(
        selfType: PlayerType.player1,
        stage: RoomDuelEnded(),
      ),
    );

    expect(find.text('失败'), findsOneWidget);
    expect(find.text('这场决斗落败'), findsOneWidget);
    expect(find.text('结束原因 · 认输'), findsOneWidget);
  });

  testWidgets('观战者：中性标题，按胜负展示胜者名', (tester) async {
    await pumpWith(
      tester,
      result: winResult(),
      room: const DuelRoomState(
        selfType: PlayerType.observer,
        stage: RoomDuelEnded(),
      ),
    );

    expect(find.text('决斗结束'), findsOneWidget);
    expect(find.text('玩家A 获胜'), findsOneWidget);
  });

  testWidgets('观战者：名字缺失时不能兜底成「自己 / 对手」', (tester) async {
    await pumpWith(
      tester,
      result: const {
        'didWin': false,
        'winPlayer': 0,
        'reason': 0x01,
        // 故意不给 selfName / opponentName，逼出兜底分支。
        'selfLp': 8000,
        'opponentLp': 0,
      },
      room: const DuelRoomState(
        selfType: PlayerType.observer,
        stage: RoomDuelEnded(),
      ),
    );

    expect(find.textContaining('玩家 1'), findsWidgets);
    expect(find.textContaining('玩家 2'), findsWidgets);
    // 观战者不占任何一方的席位，这两个词都不该出现。
    expect(find.text('自己'), findsNothing);
    expect(find.text('对手'), findsNothing);
    expect(find.text('决斗结束'), findsOneWidget);
  });

  testWidgets('平局：中性文案与平局决胜原因', (tester) async {
    await pumpWith(
      tester,
      result: const {
        'didWin': false,
        'winPlayer': 2,
        'reason': 0x54,
        'selfName': '玩家A',
        'opponentName': '玩家B',
        'selfLp': 8000,
        'opponentLp': 8000,
      },
      room: const DuelRoomState(
        selfType: PlayerType.player1,
        stage: RoomDuelEnded(),
      ),
    );

    expect(find.text('平局'), findsOneWidget);
    expect(find.text('双方战平'), findsOneWidget);
    expect(find.text('结束原因 · 平局决胜'), findsOneWidget);
  });

  testWidgets('换备阶段：按钮为「进入换备阶段」，点击后同实例不再展示', (tester) async {
    await pumpWith(
      tester,
      result: winResult(),
      room: const DuelRoomState(
        selfType: PlayerType.player1,
        stage: RoomSideDecking(),
      ),
    );

    expect(find.text('进入换备阶段'), findsOneWidget);
    expect(find.text('胜利'), findsOneWidget);

    await tester.tap(find.text('进入换备阶段'));
    await tester.pump();
    // 同一结果实例已被关闭：本页退化为空白占位。
    expect(find.text('胜利'), findsNothing);
    expect(find.text('进入换备阶段'), findsNothing);
  });

  testWidgets('无结果：渲染等待提示，不展示任何结算内容', (tester) async {
    await pumpWith(
      tester,
      result: null,
      room: const DuelRoomState(
        selfType: PlayerType.player1,
        stage: RoomInDuel(isFirstTurn: true),
      ),
    );

    expect(find.text('正在获取本局结果…'), findsOneWidget);
    expect(find.text('胜利'), findsNothing);
    expect(find.text('失败'), findsNothing);
    expect(find.text('返回大厅'), findsNothing);
  });

  testWidgets('使用可用窗口并只展示真实战报关键回合', (tester) async {
    tester.view.physicalSize = const Size(1266, 651);
    tester.view.devicePixelRatio = 1.5;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpWith(
      tester,
      result: winResult(),
      turnCount: 3,
      duelLogs: const [
        '决斗开始。',
        '《玩家A》的回合。',
        '《玩家B》 受到 2500 点伤害。',
        '《玩家B》 青眼白龙 召唤成功。',
      ],
      room: const DuelRoomState(
        selfType: PlayerType.player1,
        stage: RoomDuelEnded(),
        roomId: 'A7F3',
        selectedDeckName: '青眼白龙 · 混沌龙',
      ),
    );

    final canvas = tester.getSize(
      find.byKey(const Key('duel-end-design-canvas')),
    );
    expect(canvas, const Size(844, 434));
    expect(find.text('TURN 03'), findsOneWidget);
    expect(find.text('T01'), findsWidgets);
    expect(find.textContaining('受到 2500 点伤害'), findsOneWidget);
    expect(find.textContaining('召唤成功'), findsOneWidget);
    expect(find.textContaining('MSG_'), findsNothing);
  });

  testWidgets('无战报时仅用起止 LP 降级，不伪造关键事件', (tester) async {
    await pumpWith(
      tester,
      result: winResult(),
      turnCount: 9,
      room: const DuelRoomState(
        selfType: PlayerType.player1,
        stage: RoomDuelEnded(),
      ),
    );

    expect(find.text('暂无可用历史记录'), findsOneWidget);
    expect(find.text('TURN 09'), findsOneWidget);
  });

  testWidgets('结算页是平级页：不再自绘模态遮罩', (tester) async {
    await pumpWith(
      tester,
      result: winResult(),
      room: const DuelRoomState(
        selfType: PlayerType.player1,
        stage: RoomDuelEnded(),
      ),
    );

    // 叠层时代的 ModalBarrier 已随 tab 化移除；MaterialApp 路由自带的
    // 那一层不算本页内容，所以限定在本页子树内断言。
    expect(
      find.descendant(
        of: find.byType(DuelEndPage),
        matching: find.byType(ModalBarrier),
      ),
      findsNothing,
    );
  });
}
