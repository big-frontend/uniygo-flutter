/// 选择窗口 HUD 的 widget 级测试。
///
/// 覆盖 code review 的对局级修复：
/// - 是/否弹窗「否」恒显（否则无法拒绝发动效果）；
/// - 选项落在墓地等不可点击区域时回退 modal 卡网格（否则软锁）；
/// - modal 有遮罩 + 可取消连锁显示「不连锁」出口。
library;

import 'dart:async';
import 'package:biz/duel/chat/duel_chat_provider.dart';
import 'package:biz/duel/states/duel_chat_state.dart';
import 'dart:typed_data';

import 'package:biz/duel/field/select_provider.dart';
import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/duel/states/duel_room_state.dart';
import 'package:biz/duel/states/field_card.dart';
import 'package:duel_room3/widgets/astral_frame.dart';
import 'package:biz/duel/states/duel_board_state.dart';
import 'package:biz/duel/field/inspector_provider.dart';
import 'package:duel_room3/field/duel_field_page.dart';
import 'package:duel_room3/field/widgets/field_scene.dart';
import 'package:duel_room3/field/models/field_layout.dart';
import 'package:duel_room3/field/models/table_projection.dart';
import 'package:duel_room3/field/widgets/field_drawer.dart';
import 'package:duel_room3/field/widgets/field_chrome.dart';
import 'package:flutter/gestures.dart';
import 'package:biz/widgets/card_image.dart';
import 'package:biz/service_providers.dart';
import 'package:biz/ygo_data_service.dart';
import 'package:biz/ygo_sound_service.dart';
import 'package:duelink/duelink.dart' hide CardInfo;
import 'package:duelink/duelink.dart' as dl show CardInfo;
import 'package:biz/duel/field/action_menu_provider.dart';
import 'package:duel_room3/field/widgets/selector/card_grid_select_dialog.dart';
import 'package:duel_room3/field/widgets/selector/announce_card_dialog.dart';
import 'package:duel_room3/field/widgets/selector/counter_allocator_dialog.dart';
import 'package:duel_room3/field/widgets/selector/duel_rps_dialog.dart';
import 'package:duel_room3/field/widgets/selector/select_option_dialog.dart';
import 'package:duel_room3/field/widgets/selector/select_position_dialog.dart';
import 'package:duel_room3/field/widgets/selector/select_yes_no_dialog.dart';
import 'package:duel_room3/field/widgets/confirm/confirm_cards_dialog.dart';
import 'package:duel_room3/field/duel_select_overlay.dart';
import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:resource_data/ygo_data.dart';
import 'package:biz/duel/states/select/select_prompt.dart';

// ── 桩（对齐 packages/biz/test 的测试基座） ──

class _StubCardService extends ICardService {
  @override
  dynamic envType;
  @override
  Future<CardInfo?> getCard(int code) async => null;
  @override
  Future<Uint8List> getCardImage(int code) => throw UnimplementedError();
  @override
  String getCardImageUrl(int code) => '';
  @override
  Future<List<CardInfo>> searchCards(String keyword) async => const [];
  @override
  Future<List<CardInfo>> searchCombined({
    String? query,
    int? cardType,
    int? attribute,
    int? race,
    int maxResults = 100,
  }) async => const [];
}

class _StubDeckService extends IDeckService {
  @override
  Future<List<DeckInfo>> loadDeckList() async => const [];
}

class _StubBanlistService extends IBanlistService {
  @override
  LfTable? getLfTable(int hash) => null;
}

/// 记录回包的假决斗服务。
class _RecordingDuelService implements IDuelService {
  final responses = <CtosGameMsgResponse>[];

  @override
  void playGameResponse(CtosGameMsgResponse response) {
    responses.add(response);
  }

  @override
  Stream<RoomStage> get onRoomStageChange => const Stream.empty();
  @override
  Stream<YgoStocMsg> get onServerMessage => const Stream.empty();
  @override
  Stream<YgoStocMsg> get onChatServerMessage => const Stream.empty();
  @override
  Stream<DuelPhase> get onDuelPhaseMessage => const Stream.empty();
  @override
  ConnectionState get connectionState => ConnectionConnected();
  @override
  Future<void> connect(Uri address) async {}
  @override
  Future<void> disconnect() async {}
  @override
  void setPlayerName(String name) {}
  @override
  void enterRoom(String password) {}
  @override
  void submitDeck(
    Uint8List mainDeck,
    Uint8List extraDeck, [
    Uint8List? sideDeck,
  ]) {}
  @override
  void ready() {}
  @override
  void unready() {}
  @override
  void startDuel() {}
  @override
  void kickPlayer(int pos) {}
  @override
  void becomeObserver() {}
  @override
  void becomeDuelist() {}
  @override
  void chooseHand(HandType hand) {}
  @override
  void chooseTurnOrder(bool goFirst) {}
  @override
  void surrender() {}
  @override
  void confirmTime() {}
  @override
  void sendChat(String message) {}
}

class _Chat extends DuelChatNotifier {
  void receive(String message) {
    state = DuelChatState(
      messages: [
        ...state.messages,
        ChatMessage(
          playerIndex: 1,
          name: '对方',
          message: message,
          time: DateTime.now(),
        ),
      ],
    );
  }
}

class _Room extends DuelRoomNotifier {
  void spectate() => state = state.copyWith(selfType: PlayerType.observer);

  @override
  DuelRoomState build() => const DuelRoomState(
    stage: RoomInDuel(isFirstTurn: true),
    selfType: PlayerType.player1,
  );
}

class _Board extends DuelBoardNotifier {
  @override
  DuelBoardState build() => const DuelBoardState(
    selfHand: [123, 456],
    selfGraveCodes: [456],
    selfGrave: 1,
    oppExtra: 13,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _RecordingDuelService svc;
  late ProviderContainer container;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    svc = _RecordingDuelService();
    container = ProviderContainer(
      overrides: [
        duelRoomProvider.overrideWith(_Room.new),
        duelChatProvider.overrideWith(_Chat.new),
        duelBoardProvider.overrideWith(_Board.new),
        duelServiceProvider.overrideWithValue(svc),
        dataServiceProvider.overrideWithValue(
          YgoDataService(
            cardService: _StubCardService(),
            deckService: _StubDeckService(),
            banlistService: _StubBanlistService(),
          ),
        ),
        ygoSoundServiceProvider.overrideWithValue(YgoSoundService()),
      ],
    );
  });
  tearDown(() => container.dispose());

  Future<void> pumpOverlay(WidgetTester tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: Stack(children: [DuelSelectOverlay()])),
        ),
      ),
    );
  }

  void openWindow(SelectPrompt select, {bool cancelable = false}) {
    // 测试里题面一律按本机玩家（0）打开；可取消性是作答槽位元数据，
    // 与题面一起写入 state。
    container
        .read(selectProvider.notifier)
        .setSelect(select, cancelable: cancelable);
  }

  // HUD 独立于 Flame，保持 GPU 初始化挂起，避免依赖测试机的图形后端。
  Future<void> pumpField(
    WidgetTester tester, {
    Future<void> Function()? initializeGpu,
    VoidCallback? onSceneReady,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(844, 390);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            resizeToAvoidBottomInset: false,
            body: DuelFieldPage3D(
              players: const [],
              initializeGpu: initializeGpu ?? () => Completer<void>().future,
              onSceneReady: onSceneReady,
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));
  }

  testWidgets('GPU 不可用直接显示加载失败，重试不误报场景就绪', (tester) async {
    var attempts = 0;
    var ready = 0;
    await pumpField(
      tester,
      initializeGpu: () async {
        attempts++;
        throw UnsupportedError('GPU unavailable');
      },
      onSceneReady: () => ready++,
    );
    expect(find.text('3D 场地加载失败'), findsOneWidget);
    expect(find.text('退出房间'), findsOneWidget);
    expect(find.byType(FieldScene), findsNothing);
    expect(find.byType(FieldRail), findsNothing);
    expect(find.byKey(const ValueKey('duel-world')), findsNothing);
    await tester.tap(find.text('重试'));
    await tester.pump();
    await tester.pump();
    expect(attempts, 2);
    expect(ready, 0);
    expect(find.text('3D 场地加载失败'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('场地跨断点保持同一张牌和对局，超宽屏自动停靠日志', (tester) async {
    await pumpField(tester);
    await tester.tap(find.byKey(const ValueKey('pick-0_2_0')));
    await tester.pump();
    for (final size in [
      const Size(640, 360),
      const Size(480, 320),
      const Size(1280, 800),
      const Size(667, 320),
      const Size(844, 390),
      const Size(1024, 768),
      const Size(1280, 720),
      const Size(1440, 900),
      const Size(1920, 1080),
      const Size(2560, 1080),
    ]) {
      tester.view.physicalSize = size;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(tester.takeException(), isNull, reason: '$size');
      expect(container.read(inspectorProvider).inspectedCardCode, 123);
      expect(find.byType(FieldDrawer), findsNothing);
      expect(
        tester
            .getSize(find.byKey(const ValueKey('duel-chat-button')))
            .shortestSide,
        greaterThanOrEqualTo(44 - 1e-9),
      );
    }
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(container.read(inspectorProvider).showInspector, isFalse);
    expect(find.text('退出房间'), findsNothing);
  });

  testWidgets('右键和长按只检视，点按按题面回包，过期输入无效', (tester) async {
    await pumpField(tester);
    final input = tester
        .widget<FieldCommands>(find.byType(FieldCommands))
        .input;
    final before = input.generation;
    final card = find.byKey(const ValueKey('pick-0_2_0'));
    final held = await tester.startGesture(tester.getCenter(card));
    openWindow(
      const CardPrompt(
        options: [
          SelectOption(
            code: 123,
            controller: 0,
            zone: CARD_ZONE_HAND,
            sequence: 0,
          ),
          SelectOption(
            code: 456,
            controller: 0,
            zone: CARD_ZONE_HAND,
            sequence: 1,
          ),
        ],
      ),
    );
    await tester.pump();
    await held.up();
    await tester.pump();
    input.pick('0_2_0', started: before);
    expect(svc.responses, isEmpty);
    await tester.tap(
      card,
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await tester.pump();
    expect(container.read(inspectorProvider).inspectedCardCode, 123);
    await tester.longPress(card);
    await tester.pump();
    expect(svc.responses, isEmpty);
    await tester.tap(card);
    await tester.pump();
    expect(svc.responses, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  void offerSummon({
    bool field = false,
    bool extraActions = false,
    bool grave = false,
  }) {
    container
        .read(selectProvider.notifier)
        .applyIdleCmd(
          MsgSelectIdleCmd(
            player: 0,
            enableBp: true,
            enableEp: true,
            enableShuffle: false,
            commandGroups: [
              for (final type in IdleCmdType.values.where(
                (t) => t != IdleCmdType.unknown,
              ))
                MsgIdleCmdGroup(
                  type: type,
                  options: [
                    if (grave && type == IdleCmdType.activate)
                      const MsgIdleCmdOption(
                        cardInfo: dl.CardInfo(
                          code: 456,
                          controller: 0,
                          location: CARD_ZONE_GRAVE,
                          sequence: 0,
                        ),
                        response: 2,
                      ),
                    if (field && type == IdleCmdType.activate)
                      const MsgIdleCmdOption(
                        cardInfo: dl.CardInfo(
                          code: 789,
                          controller: 0,
                          location: CARD_ZONE_MZONE,
                          sequence: 2,
                        ),
                        response: 1,
                      ),
                    if (type == IdleCmdType.summon ||
                        (extraActions &&
                            (type == IdleCmdType.mset ||
                                type == IdleCmdType.activate)))
                      MsgIdleCmdOption(
                        cardInfo: const dl.CardInfo(
                          code: 123,
                          controller: 0,
                          location: CARD_ZONE_HAND,
                          sequence: 0,
                        ),
                        response: type.index,
                      ),
                  ],
                ),
            ],
          ),
        );
  }

  testWidgets('侧栏浮层关闭后轨道恢复点选，只提交合法阶段', (tester) async {
    await pumpField(tester);
    tester.view.physicalSize = const Size(1920, 1080);
    offerSummon();
    await tester.pump();
    await tester.tap(find.byTooltip('决斗日志'));
    await tester.pump(); // 挂载侧栏后再推进滑入动画。
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byType(FieldDrawer), findsOneWidget);
    await tester.tap(find.byTooltip('关闭侧栏'));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(
      find.descendant(of: find.byType(FieldRail), matching: find.text('M2')),
    );
    await tester.pump();
    expect(svc.responses, isEmpty);
    await tester.tap(
      find.descendant(of: find.byType(FieldRail), matching: find.text('BP')),
    );
    await tester.pump();
    expect(svc.responses, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  // 使用带 Flutter GPU 的测试后端单独运行这一条，验证实战渲染路径。
  testWidgets('GPU 首帧同步手牌，缩放后可点选 3D 场地和屏幕手牌', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: DuelFieldPage3D(players: [])),
        ),
      ),
    );
    for (int i = 0; i < 100; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 24));
      final scene = find.byType(FieldScene);
      if (scene.evaluate().isNotEmpty &&
          tester.widget<FieldScene>(scene).game.isMounted) {
        break;
      }
    }
    expect(find.byType(FieldScene), findsOneWidget, reason: 'GPU 启动后须挂载场景');
    final game = tester.widget<FieldScene>(find.byType(FieldScene)).game;
    expect(game.isSceneReady, isTrue);
    expect(game.handFanSelf.cardCount, 2);
    final grave = game.zoneGrid.pileOf('self_grave')!.topCard!;
    offerSummon(grave: true);
    await tester.pump();
    expect(grave.alert, isTrue);
    expect(game.zoneGrid.pileOf('opp_extra')!.topCard!.alert, isFalse);
    openWindow(
      const ChainPrompt(
        options: [
          SelectOption(
            code: 123,
            controller: 0,
            zone: CARD_ZONE_HAND,
            sequence: 0,
          ),
        ],
      ),
      cancelable: true,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 240));
    expect(game.handFanSelf.selectableSequences, contains(0));
    expect(grave.alert, isFalse);
    container.read(selectProvider.notifier).cancelSelect();
    await tester.pump();

    for (final size in const [
      Size(844, 390),
      Size(1024, 768),
      Size(1180, 820),
      Size(1920, 1080),
    ]) {
      tester.view.physicalSize = size;
      for (int i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 80));
      }
      final rect = tester.getRect(find.byType(FieldScene));
      final slot = Field3DLayout.buildSlots(
        0,
      ).firstWhere((s) => s.label == 'self_m_2');
      final point =
          rect.center +
          MatrixUtils.transformPoint(
            TableProjection.plane(rect.size, 0),
            Offset(slot.center.x, slot.center.z) * TableProjection.unit,
          );
      game.lastTapResult = null;
      await tester.tapAt(point);
      await tester.pump();
      expect(game.lastTapResult, 'slot:${slot.id}');
      await tester.tap(find.byKey(const ValueKey('pick-0_2_0')));
      await tester.pump();
      expect(container.read(inspectorProvider).inspectedCardCode, 123);
      await tester.binding.handlePopRoute();
      await tester.pump();
    }
    await tester.pumpWidget(const SizedBox.shrink());
    // 测试卡没有图源，耗尽共用缓存的异步重试计时器。
    await tester.pump(const Duration(seconds: 30));
  }, skip: !const bool.fromEnvironment('R3_GPU_TEST'));

  final menuFrame = find.descendant(
    of: find.byType(FieldCommands),
    matching: find.byType(AstralFrame),
  );
  final menuRow = find.descendant(
    of: find.byType(FieldCommands),
    matching: find.byType(Row),
  );

  testWidgets('手牌菜单锁定抬起卡片，移动到邻卡不改变菜单，关闭后恢复悬停', (tester) async {
    await pumpField(tester);
    offerSummon();
    await tester.pump();
    final first = find.byKey(const ValueKey('pick-0_2_0'));
    final other = find.byKey(const ValueKey('pick-0_2_1'));
    final rest = tester.getRect(other);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(first));
    await tester.pump();
    await mouse.down(tester.getCenter(first));
    await mouse.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    final anchor = tester.getRect(first);
    final frame = tester.getRect(menuFrame);
    expect(anchor.top, lessThan(rest.top));
    expect(frame.center.dx, closeTo(anchor.center.dx, .1));
    expect(
      frame.width,
      lessThan(tester.getSize(find.byType(FieldCommands)).width * .8),
    );
    expect(tester.getCenter(menuRow).dx, closeTo(frame.center.dx, .1));
    await mouse.moveTo(rest.center);
    await tester.pump();
    expect(tester.getRect(other), rest);
    expect(tester.getRect(first), anchor);
    expect(tester.getRect(menuFrame), frame);
    container.read(actionMenuProvider.notifier).close();
    await tester.pump();
    expect(tester.getRect(other).top, lessThan(rest.top));
    expect(tester.getRect(first).top, rest.top);
  });

  testWidgets('召唤、盖放、发动效果三项菜单左右只留等宽内边距', (tester) async {
    await pumpField(tester);
    tester.view.physicalSize = const Size(1800, 1038);
    offerSummon(extraActions: true);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('pick-0_2_0')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(container.read(handActionMenuProvider), hasLength(3));
    final frame = tester.getRect(menuFrame);
    final row = tester.getRect(menuRow);
    expect(row.left - frame.left, closeTo(frame.right - row.right, .1));
    expect(frame.width - row.width, inInclusiveRange(1, 26));
    expect(tester.takeException(), isNull);
  });

  testWidgets('场上卡菜单紧贴关闭键和操作按钮，悬停手牌不抬起', (tester) async {
    await pumpField(tester);
    offerSummon(field: true);
    await tester.pump();
    container
        .read(actionMenuProvider.notifier)
        .openField(
          const FieldCard(
            code: 789,
            controller: 0,
            zone: CARD_ZONE_MZONE,
            sequence: 2,
            position: 1,
          ),
        );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(container.read(fieldActionMenuProvider), hasLength(1));
    final frame = tester.getRect(menuFrame);
    final row = tester.getRect(menuRow);
    expect(frame.center.dx, closeTo(row.center.dx, .1));
    expect(frame.width - row.width, lessThan(20));
    final hand = find.byKey(const ValueKey('pick-0_2_0'));
    final rest = tester.getRect(hand);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    addTearDown(mouse.removePointer);
    await mouse.moveTo(rest.center);
    await tester.pump();
    expect(tester.getRect(hand), rest);
    expect(tester.getRect(menuFrame), frame);
  });

  testWidgets('手牌指令从当前菜单派发，已关闭的菜单不能响应', (tester) async {
    await pumpField(tester);
    offerSummon();
    await tester.pump();
    final hand = find.byKey(const ValueKey('pick-0_2_0'));
    await tester.tap(hand);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    final label = container.read(handActionMenuProvider).single.label;
    final button = find.widgetWithText(FilledButton, label);
    final obsolete = tester.widget<FilledButton>(button).onPressed!;
    // 手牌菜单不再显示关闭按钮；验证关闭状态使旧回调失效。
    container.read(actionMenuProvider.notifier).close();
    await tester.pump();
    expect(container.read(actionMenuProvider), isNull);
    await tester.tap(hand);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    obsolete();
    expect(svc.responses, isEmpty);
    await tester.tap(button);
    await tester.pump();
    expect(svc.responses, hasLength(1));
    expect(container.read(actionMenuProvider), isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('观战者能检视公开卡，不能调用手牌或阶段指令', (tester) async {
    await pumpField(tester);
    (container.read(duelRoomProvider.notifier) as _Room).spectate();
    offerSummon();
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('pick-0_2_0')));
    await tester.pump();
    expect(container.read(inspectorProvider).inspectedCardCode, 123);
    expect(container.read(actionMenuProvider), isNull);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.byTooltip('连锁响应'), findsNothing);
    expect(svc.responses, isEmpty);
  });

  testWidgets('场地聊天按时间排列，能滚动回看弹幕期间的记录', (tester) async {
    await pumpField(tester);
    final chat = container.read(duelChatProvider.notifier) as _Chat;
    for (var i = 0; i < 30; i++) {
      chat.receive('消息$i');
    }
    await tester.pump();
    expect(
      tester.getCenter(find.text('消息28')).dy,
      lessThan(tester.getCenter(find.text('消息29')).dy),
    );
    await tester.tap(find.byTooltip('开启弹幕'));
    await tester.pump();
    chat.receive('弹幕消息');
    await tester.pump();
    await tester.tap(find.byTooltip('关闭弹幕'));
    await tester.pump();
    expect(find.text('弹幕消息').hitTestable(), findsOneWidget);
    await tester.drag(
      find.byKey(const ValueKey('field-chat-history')),
      const Offset(0, 2400),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('消息0').hitTestable(), findsOneWidget);
  });

  testWidgets('沟通组切换常驻聊天和弹幕，聊天只打开输入框', (tester) async {
    await pumpField(tester);
    final history = find.byKey(const ValueKey('field-chat-history'));
    for (final size in const [
      Size(844, 390),
      Size(1180, 820),
      Size(1920, 1080),
    ]) {
      tester.view.physicalSize = size;
      await tester.pump();
      expect(tester.getRect(history).right, lessThan(size.width / 2));
      await tester.tap(find.byTooltip('开启弹幕'));
      await tester.pump();
      expect(history, findsNothing);
      expect(find.byKey(const ValueKey('duel-danmaku')), findsOneWidget);
      await tester.tap(find.byTooltip('聊天'));
      await tester.pump();
      expect(find.byType(FieldDrawer), findsNothing);
      expect(find.byType(TextField), findsOneWidget);
      await tester.tap(find.byTooltip('关闭弹幕'));
      await tester.pump();
      expect(history, findsOneWidget);
    }
  });

  testWidgets('横屏软键盘不遮挡聊天和宣言检索', (tester) async {
    await pumpField(tester);
    await tester.tap(find.byTooltip('聊天'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    tester.view.viewInsets = const FakeViewPadding(bottom: 230);
    await tester.pump();
    final edit = find.byType(TextField);
    expect(tester.getRect(edit).bottom, lessThanOrEqualTo(160));
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          resizeToAvoidBottomInset: false,
          body: AnnounceCardDialog(
            onSearch: (_) async => const [],
            onSelect: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.getRect(edit).bottom, lessThanOrEqualTo(160));
    expect(tester.takeException(), isNull);
  });

  testWidgets('关闭日志和聊天不丢草稿，模态弹窗阻断放置', (tester) async {
    await pumpField(tester);
    await tester.tap(find.byTooltip('聊天'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.enterText(find.byType(TextField), '稍等');
    await tester.tap(find.byTooltip('聊天'));
    await tester.pump();
    expect(find.byType(FieldDrawer), findsNothing);
    await tester.tap(find.byTooltip('聊天'));
    await tester.pump();
    expect(find.text('稍等'), findsOneWidget);
    openWindow(const YesNoPrompt());
    await tester.pump();
    expect(find.byType(FieldDrawer), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('是'), findsOneWidget);
    expect(svc.responses, isEmpty);
    await tester.tap(find.text('否'));
    await tester.pump();
    openWindow(
      const PlacePrompt(
        options: [
          SelectOption(
            code: 0,
            controller: 1,
            zone: CARD_ZONE_MZONE,
            sequence: 6,
          ),
          SelectOption(
            code: 0,
            controller: 0,
            zone: CARD_ZONE_MZONE,
            sequence: 0,
          ),
        ],
      ),
    );
    expect(svc.responses, hasLength(1));
    await tester.pump();
    final input = tester
        .widget<FieldCommands>(find.byType(FieldCommands))
        .input;
    input.pick('0_4_5', started: input.generation);
    expect(svc.responses, hasLength(2));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  group('是否弹窗', () {
    testWidgets('「是」「否」按钮恒显，点「否」回 selectEffectYn(0)', (tester) async {
      await pumpOverlay(tester);
      // 作答槽位不可取消（biz 从不对 yesNo 设置 cancelable）：
      // 旧实现此时不显示「否」，玩家无法拒绝发动效果。
      openWindow(const YesNoPrompt());
      await tester.pump();

      expect(find.text('是'), findsOneWidget);
      expect(find.text('否'), findsOneWidget);

      await tester.tap(find.text('否'));
      await tester.pump();
      expect(svc.responses, hasLength(1));
      expect(svc.responses.single.selectEffectYnResult, 0);
    });

    testWidgets('effectYn 同样恒显「否」', (tester) async {
      await pumpOverlay(tester);
      openWindow(const EffectYnPrompt(options: [SelectOption(code: 89631139)]));
      await tester.pump();
      expect(find.text('否'), findsOneWidget);
      await tester.tap(find.text('是'));
      await tester.pump();
      expect(svc.responses.single.selectEffectYnResult, 1);
    });
  });

  group('modal 回退（选项在非可见区域）', () {
    testWidgets('墓地取对象的 card 选择弹卡网格而非软锁', (tester) async {
      await pumpOverlay(tester);
      openWindow(
        const CardPrompt(
          min: 1,
          max: 2,
          // 两个墓地选项（单个必选项会被 biz 的 isForcedSingleSelect
          // 自动代答，那不是弹窗路径）。
          options: [
            SelectOption(
              code: 89631139,
              controller: 0,
              zone: CARD_ZONE_GRAVE,
              sequence: 0,
            ),
            SelectOption(
              code: 46986414,
              controller: 0,
              zone: CARD_ZONE_GRAVE,
              sequence: 1,
            ),
          ],
        ),
      );
      await tester.pump();

      expect(find.byType(CardGridSelectDialog), findsOneWidget);
      // 多选：勾选两张后确认
      await tester.tap(find.byType(CardImage).at(0));
      await tester.tap(find.byType(CardImage).at(1));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, '确认'));
      await tester.pump();
      expect(svc.responses.single.selectMultiPtrs, [0, 1]);
    });

    testWidgets('连锁多选默认关闭：多选项点一个立即回包，无确认按钮', (tester) async {
      await pumpOverlay(tester);
      openWindow(
        const ChainPrompt(
          min: 0,
          options: [
            SelectOption(
              code: 89631139,
              controller: 0,
              zone: CARD_ZONE_GRAVE,
              sequence: 0,
            ),
            SelectOption(
              code: 46986414,
              controller: 0,
              zone: CARD_ZONE_GRAVE,
              sequence: 1,
            ),
          ],
        ),
        cancelable: true,
      );
      await tester.pump();
      expect(find.text('选择要发动的连锁'), findsOneWidget);
      expect(find.text('确认发动'), findsNothing);
      await tester.tap(find.byType(CardImage).at(1));
      await tester.pump();
      expect(svc.responses.single.selectSinglePtr, 1);
    });

    testWidgets('开启连锁多选：按发动顺序勾选后确认', (tester) async {
      container.read(ygoSettingsProvider.notifier).setChainMultiSelect(true);
      await pumpOverlay(tester);
      openWindow(
        const ChainPrompt(
          min: 0,
          options: [
            SelectOption(
              code: 89631139,
              controller: 0,
              zone: CARD_ZONE_GRAVE,
              sequence: 0,
            ),
            SelectOption(
              code: 46986414,
              controller: 0,
              zone: CARD_ZONE_GRAVE,
              sequence: 1,
            ),
          ],
        ),
        cancelable: true,
      );
      await tester.pump();
      expect(find.text('按发动顺序选择连锁，可多选'), findsOneWidget);
      await tester.tap(find.byType(CardImage).at(1));
      await tester.pump();
      await tester.tap(find.byType(CardImage).at(0));
      await tester.pump();
      expect(svc.responses, isEmpty);
      await tester.tap(find.textContaining('确认发动'));
      await tester.pump();
      expect(svc.responses.single.selectSinglePtr, 1);
    });

    testWidgets('可取消连锁显示「不连锁」，点了回 -1', (tester) async {
      await pumpOverlay(tester);
      openWindow(
        const ChainPrompt(
          min: 0,
          options: [
            SelectOption(
              code: 46986414,
              controller: 0,
              zone: CARD_ZONE_GRAVE,
              sequence: 1,
            ),
          ],
        ),
        cancelable: true,
      );
      await tester.pump();

      expect(find.text('不连锁'), findsOneWidget);
      await tester.tap(find.text('不连锁'));
      await tester.pump();
      expect(svc.responses.single.selectSinglePtr, -1);
    });

    testWidgets('modal 有遮罩（阻断场地点击穿透）', (tester) async {
      await pumpOverlay(tester);
      openWindow(
        const CardPrompt(
          min: 1,
          max: 2,
          options: [
            SelectOption(
              code: 89631139,
              controller: 0,
              zone: CARD_ZONE_GRAVE,
              sequence: 0,
            ),
            SelectOption(
              code: 46986414,
              controller: 0,
              zone: CARD_ZONE_GRAVE,
              sequence: 1,
            ),
          ],
        ),
      );
      await tester.pump();
      // 65% 黑遮罩存在
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Container && w.color == Colors.black.withValues(alpha: 0.65),
        ),
        findsOneWidget,
      );
    });
  });

  for (final size in const [
    Size(640, 360),
    Size(480, 272),
    Size(1280, 800),
    Size(844, 390),
  ]) {
    testWidgets('$size 大字号长题面仍可操作弹窗和选卡列表', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final title = '请选择要发动效果的卡片，然后确认操作。' * 16;
      Future<void> show(Widget widget, String action) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: MediaQuery(
                data: MediaQueryData(
                  size: size,
                  textScaler: TextScaler.linear(1.25),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Center(child: widget),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(
          tester.takeException(),
          isNull,
          reason: '$size ${widget.runtimeType}',
        );
        expect(
          find.text(action).hitTestable(),
          findsOneWidget,
          reason: '$size ${widget.runtimeType}',
        );
      }

      await show(DuelYesNoDialog(title: title, onYes: () {}, onNo: () {}), '否');
      await show(DuelRpsDialog(onPick: (_) {}), '石头');
      await show(
        DuelPositionDialog(
          select: const PositionPrompt(
            options: [
              SelectOption(code: 0, position: 1),
              SelectOption(code: 0, position: 4),
              SelectOption(code: 0, position: 8),
            ],
          ),
          onPick: (_) {},
        ),
        '里侧守备',
      );
      await show(
        DuelOptionDialog(
          hint: title,
          select: const OptionPrompt(
            options: [SelectOption(code: 0, label: '选择目标')],
          ),
          onPick: (_) {},
        ),
        '选择目标',
      );
      final options = List.filled(30, const SelectOption(code: 0, level: 3));
      await show(
        CardGridSelectDialog(
          select: CardPrompt(min: 1, max: 2, options: options),
          title: title,
          onSubmit: (_) {},
          onCancel: () {},
        ),
        '取消',
      );
      await show(
        CounterAllocatorDialog(
          select: CounterPrompt(options: options, counterRequired: 1),
          hint: title,
          cardNameBuilder: (_) => title,
          onSubmit: (_) {},
          onCancel: () {},
        ),
        '取消',
      );
      expect(find.byIcon(Icons.add_circle_outline).hitTestable(), findsWidgets);
      await show(
        ConfirmCardsDialog(
          title: title,
          codes: List.filled(20, 0),
          cardNameBuilder: (_) => title,
          onDismiss: () {},
        ),
        '确认',
      );
    });
  }

  group('CardGridSelectDialog', () {
    SelectPrompt multiSelect() => const CardPrompt(
      min: 2,
      max: 2,
      options: [
        SelectOption(code: 89631139),
        SelectOption(code: 46986414),
        SelectOption(code: 15025844),
      ],
    );

    Widget wrap(Widget child) => MaterialApp(
      home: Scaffold(body: Center(child: child)),
    );

    testWidgets('多选：数量不足不能确认，选满后提交', (tester) async {
      List<int>? submitted;
      await tester.pumpWidget(
        wrap(
          CardGridSelectDialog(
            select: multiSelect(),
            title: '选择卡片',
            onSubmit: (indices) => submitted = indices,
          ),
        ),
      );
      // 未选满：确认禁用
      final confirmBefore = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, '确认'),
      );
      expect(confirmBefore.onPressed, isNull);

      await tester.tap(find.byType(CardImage).at(0));
      await tester.tap(find.byType(CardImage).at(2));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, '确认'));
      await tester.pump();
      expect(submitted, [0, 2]);
    });

    testWidgets('排序模式：按点选顺序提交', (tester) async {
      List<int>? submitted;
      await tester.pumpWidget(
        wrap(
          CardGridSelectDialog(
            select: multiSelect(),
            title: '排序',
            ordered: true,
            submitLabel: '确认排序',
            onSubmit: (indices) => submitted = indices,
          ),
        ),
      );
      await tester.tap(find.byType(CardImage).at(2));
      await tester.tap(find.byType(CardImage).at(0));
      await tester.pump();
      // 未选满不可提交
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, '确认排序 (2/3)'),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.byType(CardImage).at(1));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, '确认排序 (3/3)'));
      await tester.pump();
      expect(submitted, [2, 0, 1]); // 保序
    });

    testWidgets('unselect：点卡即 toggle，finishable 时显示「完成」', (tester) async {
      final toggled = <int>[];
      var finished = false;
      await tester.pumpWidget(
        wrap(
          CardGridSelectDialog(
            select: const UnselectPrompt(
              min: 1,
              max: 1,
              finishable: true,
              // 模拟服务端一轮 toggle 后重开的窗口：已有 1 张勾选
              initialSelectedIndices: [0],
              options: [SelectOption(code: 89631139)],
            ),
            title: '解除选择',
            onImmediateTap: toggled.add,
            submitLabel: '完成',
            onSubmit: (_) => finished = true,
          ),
        ),
      );
      await tester.tap(find.byType(CardImage).first);
      expect(toggled, [0]);
      await tester.tap(find.widgetWithText(FilledButton, '完成'));
      await tester.pump();
      expect(finished, isTrue);
    });
  });
}
