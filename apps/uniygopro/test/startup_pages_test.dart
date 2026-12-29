/// 开屏 / 登录 / 主页 / 对战模式的渲染与交互冒烟测试。
library;

import 'dart:convert';

import 'package:biz/route.dart';
import 'package:biz/ygo_sound_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uniygopro/home/home_page.dart';
import 'package:uniygopro/config/servers.dart';
import 'package:uniygopro/create_room/models/mode_models.dart';
import 'package:uniygopro/create_room/widgets/join_room_button.dart';
import 'package:uniygopro/create_room/create_room_page.dart';
import 'package:account/account.dart' show LoginPage;
import 'package:uniygopro/splash/splash_page.dart';
import 'package:ygo_settings/theme/duel_theme.dart';
import 'package:ygo_settings/ygo_settings.dart';

void _useDesktopSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Widget _app(Widget page, {ProviderContainer? container}) {
  final app = MaterialApp(home: page);
  if (container != null) {
    return UncontrolledProviderScope(container: container, child: app);
  }
  return ProviderScope(child: app);
}

Future<void> _noopPreload() async {}

void main() {
  setUp(() {
    YgoSoundService.enabled = false;
  });

  testWidgets('开屏：品牌字标与资源校验进度', (tester) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(
      _app(const SplashPage(preloadDatabase: _noopPreload)),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('uniy'), findsOneWidget);
    expect(find.text('go'), findsOneWidget);
    expect(find.text('决斗终端'), findsOneWidget);
    expect(find.text('REAL-TIME DUAL CLIENT'), findsNothing);
    expect(find.text('REAL-TIME DUEL CLIENT'), findsOneWidget);
    expect(find.text('第 26 赛季'), findsOneWidget);
    expect(find.textContaining('正在校验卡表与卡图资源'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 卸载以停止动画（正常流程会自动跳转，这里只验证首屏渲染）。
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('登录：账号密码表单与游客入口', (tester) async {
    SharedPreferences.setMockInitialValues({});
    _useDesktopSurface(tester);
    await tester.pumpWidget(_app(const LoginPage()));
    await tester.pumpAndSettle();

    expect(find.text('账号登录'), findsOneWidget);
    expect(find.text('使用 MyCard 账号进入主页'), findsOneWidget);
    expect(find.text('用户名'), findsOneWidget);
    expect(find.text('密码'), findsOneWidget);
    expect(find.text('登 录'), findsOneWidget);
    expect(find.text('游客进入主页'), findsOneWidget);
    expect(find.text('记住账号'), findsOneWidget);
    expect(find.byKey(const ValueKey('login-username')), findsOneWidget);
    expect(find.byKey(const ValueKey('login-password')), findsOneWidget);
    expect(find.text('20114'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('主页：新版页签 / 匹配条 / 设置弹窗（无账号页签）', (tester) async {
    SharedPreferences.setMockInitialValues({
      'home_settings.ai_server_233': false,
      'mycard_account': jsonEncode({
        'id': 42,
        'username': 'kaiba',
        'name': '海马濑人',
        'email': '',
        'token': 'fake-token',
        'external_id': 42,
        'avatar_url': '',
      }),
    });
    _useDesktopSurface(tester);
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(path: '/', builder: (_, _) => const HomePage()),
        GoRoute(
          path: Routes.deckHub,
          builder: (context, _) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('返回主页'),
              ),
            ),
          ),
        ),
        GoRoute(
          path: Routes.cardPool,
          builder: (context, _) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('返回卡池入口'),
              ),
            ),
          ),
        ),
        GoRoute(
          path: Routes.cardPack,
          builder: (context, _) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('返回卡包入口'),
              ),
            ),
          ),
        ),
        GoRoute(
          path: Routes.settings,
          pageBuilder: (context, state) => CustomTransitionPage<void>(
            key: state.pageKey,
            opaque: false,
            transitionDuration: Duration.zero,
            reverseTransitionDuration: Duration.zero,
            transitionsBuilder:
                (context, animation, secondaryAnimation, child) => child,
            child: const YgoSettingsPage(),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('公告'), findsOneWidget);
    expect(find.text('青眼白龙'), findsOneWidget);
    expect(find.text('竞技匹配 ▾'), findsOneWidget);
    expect(find.text('开始匹配'), findsOneWidget);
    // 新版底栏：比赛观看 + 卡组/卡池/卡包/战绩/商店/活动/鉴赏
    expect(find.text('比赛观看'), findsOneWidget);
    expect(find.text('卡组'), findsOneWidget);
    expect(find.text('卡池'), findsOneWidget);
    expect(find.text('卡包'), findsOneWidget);
    expect(find.text('战绩'), findsOneWidget);
    expect(find.text('商店'), findsOneWidget);
    expect(find.text('活动'), findsOneWidget);
    expect(find.text('鉴赏'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 八项页签排布在 844 设计画布内：最后一项不越出屏幕右缘（窗口 1280 宽）。
    for (final label in ['比赛观看', '卡组', '卡池', '卡包', '战绩', '商店', '活动', '鉴赏']) {
      expect(
        tester.getTopRight(find.text(label)).dx,
        lessThanOrEqualTo(1280),
        reason: '$label 越出画布右缘',
      );
    }

    // 底栏复用 Material TabBar：选中态由 TabController 与 TabBar 配色控制。
    Color? tabColor(String label) =>
        DefaultTextStyle.of(tester.element(find.text(label))).style.color;
    int activeTab() =>
        tester.widget<TabBar>(find.byType(TabBar)).controller!.index;
    expect(find.byType(TabBar), findsOneWidget);
    expect(tabColor('比赛观看'), DuelColors.accent);
    expect(tabColor('卡组'), DuelColors.textMuted);
    expect(activeTab(), 0);

    // 点击未实现页签：选中态随点击切换，原选中项恢复灰色。
    await tester.tap(find.text('战绩'));
    await tester.pumpAndSettle();
    expect(tabColor('战绩'), DuelColors.accent);
    expect(tabColor('比赛观看'), DuelColors.textMuted);
    expect(activeTab(), 4);
    // 让「即将开放」SnackBar 计时结束，避免遗留计时器。
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // 选完卡组进入卡组中心再返回：底栏保持选中「卡组」，不回到比赛观看。
    await tester.tap(find.text('卡组'));
    await tester.pumpAndSettle();
    expect(find.text('返回主页'), findsOneWidget);
    await tester.tap(find.text('返回主页'));
    await tester.pumpAndSettle();
    expect(tabColor('卡组'), DuelColors.accent);
    expect(tabColor('比赛观看'), DuelColors.textMuted);
    expect(activeTab(), 1);

    // 卡池入口：主页底栏直接进卡池页，返回后仍选中「卡池」。
    await tester.tap(find.text('卡池'));
    await tester.pumpAndSettle();
    expect(find.text('返回卡池入口'), findsOneWidget);
    await tester.tap(find.text('返回卡池入口'));
    await tester.pumpAndSettle();
    expect(tabColor('卡池'), DuelColors.accent);
    expect(activeTab(), 2);

    // 卡包入口：主页底栏直接进卡包页，返回后仍选中「卡包」。
    await tester.tap(find.text('卡包'));
    await tester.pumpAndSettle();
    expect(find.text('返回卡包入口'), findsOneWidget);
    await tester.tap(find.text('返回卡包入口'));
    await tester.pumpAndSettle();
    expect(tabColor('卡包'), DuelColors.accent);
    expect(activeTab(), 3);

    // 设置弹窗：默认画面页签，且不再包含账号页签
    await tester.tap(find.byKey(const ValueKey('home-settings')));
    await tester.pumpAndSettle();
    expect(find.text('设置'), findsOneWidget);
    expect(find.text('分辨率'), findsOneWidget);
    expect(find.text('账号'), findsNothing);

    // 对局页签需包含旧版设置的全部选项
    await tester.tap(find.text('对局'));
    await tester.pumpAndSettle();
    expect(find.text('连锁响应模式'), findsOneWidget);
    expect(find.text('连锁1 也要显示连锁动画'), findsNothing);
    expect(find.text('自动选择怪兽卡片位置'), findsOneWidget);
    expect(find.text('自动选择魔陷卡片位置'), findsOneWidget);
    expect(find.text('观战历史'), findsOneWidget);
    expect(find.text('回放速度'), findsOneWidget);
    expect(find.text('带节奏回放'), findsOneWidget);
    expect(find.text('0.5x'), findsOneWidget);
    expect(find.text('决斗场地'), findsOneWidget); // flutter test 非 Web

    // AI 设置页签：来源 + 推理模型；选 233 服时隐藏模型选择
    await tester.tap(find.text('AI 设置'));
    await tester.pumpAndSettle();
    expect(find.text('AI 来源'), findsOneWidget);
    expect(find.text('本地 AI'), findsOneWidget);
    expect(find.text('推理模型'), findsOneWidget);
    expect(find.text('端侧模型'), findsOneWidget);
    expect(find.text('远端模型'), findsOneWidget);

    await tester.tap(find.text('mercury233 AI（远端）'));
    await tester.pumpAndSettle();
    expect(find.text('推理模型'), findsNothing);
    expect(find.text('服务器 AI 无需选择推理模型，模型由服务端决定'), findsOneWidget);
    expect(tester.takeException(), isNull);

    expect(tester.takeException(), isNull);
  });

  testWidgets('怀旧服切换环境后同步规则说明和加入房间服务器', (tester) async {
    _useDesktopSurface(tester);
    final selection = ModeSelection.instance;
    final original = selection.current;
    addTearDown(() => selection.select(original));
    selection.select(DuelModes.classicEntries.first);
    await tester.pumpWidget(_app(const CreateRoomPage()));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('怀旧服'), findsOneWidget);
    await tester.tap(find.text('408 环境'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('1103 环境'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('1103 固定规则'), findsOneWidget);
    expect(find.text('2006.3'), findsNothing);
    expect(
      tester.widget<JoinRoomButton>(find.byType(JoinRoomButton)).fallbackEnv,
      DuelEnvironment.env1103,
    );

    String? tip() => tester
        .widget<Tooltip>(find.byKey(const ValueKey('rule-title-tip')))
        .message;
    expect(tip(), contains('1103 环境说明'));
    await tester.tap(find.text('1103 环境'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('1209 环境'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('2012.9.1'), findsOneWidget);
    expect(tip(), contains('1209 环境说明'));
    expect(
      tester
          .widget<JoinRoomButton>(find.byType(JoinRoomButton))
          .fallbackEnv
          .isClassic,
      isFalse,
    );

    expect(selection.current.id, 'friend-1209');
    expect(tester.takeException(), isNull);
  });

  testWidgets('建房：底部页签 / 匹配盘 / 各页签配置', (tester) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(_app(const CreateRoomPage()));
    // 匹配盘有常驻旋转动画，不能用 pumpAndSettle。
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byKey(const ValueKey('create-room-back')), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);
    expect(find.text('对战'), findsNothing);
    expect(find.text('← 返回大厅'), findsNothing);
    expect(find.text('选择模式后开始匹配'), findsNothing);
    expect(find.text('竞技匹配'), findsOneWidget);
    expect(find.text('娱乐匹配'), findsOneWidget);
    expect(find.text('开始匹配'), findsOneWidget);
    expect(find.text('点击进入匹配'), findsOneWidget);
    expect(find.text('均 12s · 3,214 人在线'), findsOneWidget);
    for (final label in ['匹配', '好友对战', '练习', '自由房间']) {
      expect(find.text(label), findsWidgets);
    }
    // 「加入房间」挂在页壳上：任意页签都能扫码/粘贴邀码进房。
    expect(find.byKey(const ValueKey('create-room-join')), findsOneWidget);
    expect(find.text('加入房间'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 好友对战页签 → 规则设置面板 + 创建房间
    await tester.tap(find.byKey(const ValueKey('create-room-tab-1')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('规则设置'), findsOneWidget);
    expect(find.text('卡片允许'), findsOneWidget);
    expect(find.text('初始 LP'), findsOneWidget);
    expect(find.text('初始手牌'), findsOneWidget);
    expect(find.text('不切洗卡组'), findsOneWidget);
    expect(find.text('创建房间'), findsOneWidget);

    // 规则选项复用 Flutter 下拉：点击展开、选中后回填。
    await tester.tap(find.text('OCG'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('TCG'), findsOneWidget);
    await tester.tap(find.text('TCG'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('OCG'), findsNothing);
    expect(find.text('TCG'), findsOneWidget);

    // 408 环境同样走创建房间（不再只能加入）：规则被锁定，只展示固定文案面板
    await tester.tap(find.byKey(const ValueKey('mode-entry-friend-408')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('规则设置'), findsNothing);
    expect(find.text('408 固定规则'), findsOneWidget);
    expect(find.text('不适用'), findsOneWidget);
    expect(find.text('2006.3'), findsOneWidget);
    expect(find.text('规则由环境锁定 · 不可修改'), findsOneWidget);
    expect(find.text('创建房间'), findsWidgets);
    expect(find.text('408 特殊规则 · 创建房间'), findsOneWidget);

    // 练习页签 → 规则设置面板（含赛制下拉）+ 开始人机对战
    await tester.tap(find.byKey(const ValueKey('create-room-tab-2')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('规则设置'), findsOneWidget);
    expect(find.text('赛制'), findsOneWidget);
    expect(find.text('单局'), findsOneWidget);
    expect(find.text('大师规则'), findsOneWidget);
    expect(find.text('初始 LP'), findsOneWidget);
    expect(find.text('禁限卡表'), findsOneWidget);
    expect(find.text('开始人机对战'), findsOneWidget);

    // 自由房间页签 → 左侧环境签 + 宽配置面板
    await tester.tap(find.byKey(const ValueKey('create-room-tab-3')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Koishi 通用环境'), findsOneWidget);
    expect(find.text('mycard 环境'), findsOneWidget);
    // 自由房间收敛成「面板设参数 + 圆盘建房」。
    expect(find.text('规则设置'), findsOneWidget);
    // 赛制是下拉：展开后才有「三局两胜」选项。
    await tester.tap(find.text('单局').first);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('三局两胜'), findsOneWidget);
    await tester.tap(find.text('三局两胜').first);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('最近房间'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
