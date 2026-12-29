import 'package:biz/settings/ygo_settings_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ygo_settings/ygo_settings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DuelRoomRenderer 设置', () {
    test('默认值 2D；set 后持久化并可由 provider 恢复', () async {
      SharedPreferences.setMockInitialValues({});
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await container.read(ygoSettingsProvider.notifier).ensureLoaded();
      expect(
        container.read(ygoSettingsProvider).duelRoomRenderer,
        DuelRoomRenderer.room2d,
      );

      container
          .read(ygoSettingsProvider.notifier)
          .setDuelRoomRenderer(DuelRoomRenderer.room3d);
      await pumpEventQueue();
      expect(
        container.read(ygoSettingsProvider).duelRoomRenderer,
        DuelRoomRenderer.room3d,
      );

      // 模拟重启恢复
      final restarted = ProviderContainer();
      addTearDown(restarted.dispose);
      await restarted.read(ygoSettingsProvider.notifier).ensureLoaded();
      expect(
        restarted.read(ygoSettingsProvider).duelRoomRenderer,
        DuelRoomRenderer.room3d,
      );
    });
  });

  group('YgoSettingsDialog', () {
    Widget buildDialog({VoidCallback? onClose}) {
      return ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 844,
                height: 390,
                child: YgoSettingsDialog(
                  onClose: onClose,
                  onOpenPreview: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('默认画面页：四个页签（无账号）+ 分辨率 + AI 入口', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(buildDialog());
      await tester.pump();

      expect(find.text('设置'), findsOneWidget);
      for (final label in ['画面', '音效', '对局', 'AI 设置']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.text('账号'), findsNothing);
      expect(find.text('分辨率'), findsOneWidget);
    });

    testWidgets('对局服务器：原生可切换持久化，Web 隐藏服务器项', (tester) async {
      SharedPreferences.setMockInitialValues({
        'duel_settings.server': 'mercury233',
      });
      await tester.pumpWidget(buildDialog());
      await tester.pumpAndSettle();
      await tester.tap(find.text('对局'));
      await tester.pumpAndSettle();
      if (kIsWeb) {
        expect(find.text('联机服务器'), findsNothing);
        expect(find.text('对战服务器'), findsNothing);
        expect(find.text('Koishi（Web 固定）'), findsNothing);
        expect(find.text('mercury233'), findsNothing);
        expect(find.text('等候厅'), findsOneWidget);
      } else {
        expect(find.text('联机服务器'), findsOneWidget);
        expect(find.text('对战服务器'), findsOneWidget);
        await tester.tap(find.text('Koishi'));
        await tester.pumpAndSettle();
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('duel_settings.server'), 'koishi');
        await tester.tap(find.text('mercury233'));
        await tester.pumpAndSettle();
        expect(prefs.getString('duel_settings.server'), 'mercury233');
      }
    });

    testWidgets('AI 设置页：来源 / 推理模型；选 233 后隐藏模型选择', (tester) async {
      SharedPreferences.setMockInitialValues({
        'home_settings.ai_server_233': false,
      });
      await tester.pumpWidget(buildDialog());
      await tester.pump();

      await tester.tap(find.text('AI 设置'));
      await tester.pumpAndSettle();
      expect(find.text('AI 来源'), findsOneWidget);
      expect(find.text('推理模型'), findsOneWidget);
      expect(find.text('端侧模型'), findsOneWidget);

      await tester.tap(find.text('${kIsWeb ? 'Koishi' : 'mercury233'} AI（远端）'));
      await tester.pumpAndSettle();
      expect(find.text('推理模型'), findsNothing);
      expect(find.text('服务器 AI 无需选择推理模型，模型由服务端决定'), findsOneWidget);
    });

    testWidgets('对局页按等候厅/决斗场地分组', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(buildDialog());
      await tester.pump();

      await tester.tap(find.text('对局'));
      await tester.pumpAndSettle();

      expect(find.text('等候厅'), findsOneWidget);
      expect(find.text('自动猜拳'), findsOneWidget);
      expect(find.text('自动选先后手'), findsOneWidget);
      expect(find.text('录制比赛'), findsOneWidget);
      expect(find.text('决斗场地'), findsOneWidget);
      expect(find.text('渲染模式'), findsOneWidget);
      expect(find.text('连锁响应模式'), findsOneWidget);
      expect(find.text('连锁按顺序多选'), findsOneWidget);
      expect(find.text('每次询问'), findsOneWidget);
      expect(find.text('智能响应'), findsOneWidget);
      expect(find.text('不响应'), findsOneWidget);
      expect(find.text('连锁1 也要显示连锁动画'), findsNothing);
      expect(find.text('自动选择怪兽卡片位置'), findsOneWidget);
      expect(find.text('自动选择魔陷卡片位置'), findsOneWidget);
    });

    testWidgets('连锁多选默认关闭，开启后落 SharedPreferences', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(buildDialog(onClose: () {}));
      await tester.pump();

      await tester.tap(find.text('对局'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('连锁按顺序多选'));
      final prefsBefore = await SharedPreferences.getInstance();
      expect(prefsBefore.getBool('duel_settings.chain_multi_select'), isNull);
      await tester.tap(find.text('连锁按顺序多选'));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('settings-save')));
      await tester.pumpAndSettle();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('duel_settings.chain_multi_select'), isTrue);
    });

    testWidgets('保存等候厅开关落 SharedPreferences', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(buildDialog(onClose: () {}));
      await tester.pump();

      await tester.tap(find.text('对局'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('自动猜拳'));
      await tester.tap(find.text('自动猜拳'));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('settings-save')));
      await tester.pumpAndSettle();

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('duel.auto_hand_enabled'), isTrue);
    });

    testWidgets('录制开关可关闭并在重启后恢复', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(buildDialog());
      await tester.pumpAndSettle();
      await tester.tap(find.text('对局'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('录制比赛'));
      await tester.tap(find.text('录制比赛'));
      await tester.pumpAndSettle();
      final restarted = ProviderContainer();
      addTearDown(restarted.dispose);
      await restarted.read(ygoSettingsProvider.notifier).ensureLoaded();
      expect(restarted.read(ygoSettingsProvider).recordDuels, isFalse);
    });

    testWidgets('画面页：分辨率/画质/帧率只读展示自动值', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(buildDialog(onClose: () {}));
      await tester.pump();

      // 没有消费方的三项不再做成可点项（改了也不生效会误导）。
      expect(find.text('自动 · 跟随屏幕'), findsOneWidget);
      expect(find.text('自动 · 跟随设备性能'), findsOneWidget);
      expect(find.text('自动 · 跟随屏幕刷新率'), findsOneWidget);
      expect(find.text('全屏显示'), findsNothing);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('home_settings.resolution'), isNull);
      expect(prefs.getInt('home_settings.quality'), isNull);
      expect(prefs.getInt('home_settings.fps'), isNull);
    });

    testWidgets('保存：音效开关落盘', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(buildDialog(onClose: () {}));
      await tester.pump();

      await tester.tap(find.text('音效'));
      await tester.pumpAndSettle();
      expect(find.text('音效总开关'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('settings-sound-switch')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('settings-save')));
      await tester.pumpAndSettle();

      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getBool('home_settings.sound_enabled'),
        isFalse,
        reason: '音效是纯偏好，保存时应无条件落盘',
      );
    });

    testWidgets('恢复默认：默认值立即写回偏好，无需再点保存', (tester) async {
      SharedPreferences.setMockInitialValues({
        'home_settings.sound_enabled': false,
        'home_settings.ai_server_233': true,
        'home_settings.ai_model': 2,
        'duel.auto_hand_enabled': true,
        'duel.auto_turn_order_enabled': true,
        'duel_room_renderer': 'room3d',
        'duel_settings.record_duels': false,
      });
      await tester.pumpWidget(buildDialog(onClose: () {}));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('settings-secondary')));
      await tester.pumpAndSettle();

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('home_settings.sound_enabled'), isTrue);
      expect(prefs.getBool('home_settings.ai_server_233'), isFalse);
      expect(prefs.getInt('home_settings.ai_model'), 0);
      expect(prefs.getBool('duel.auto_hand_enabled'), isFalse);
      expect(prefs.getBool('duel.auto_turn_order_enabled'), isFalse);
      expect(prefs.getString('duel_room_renderer'), 'room2d');
      expect(prefs.getBool('duel_settings.record_duels'), isTrue);
    });

    testWidgets('恢复默认：重置全局自动开关', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(buildDialog(onClose: () {}));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('settings-secondary')));
      await tester.pumpAndSettle();

      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getBool('duel.auto_hand_enabled'),
        isFalse,
        reason: '恢复默认应把等候厅自动开关也重置',
      );
    });

    testWidgets('等候厅开关：初值来自全局设置，切换写入 provider 并持久化', (tester) async {
      SharedPreferences.setMockInitialValues({
        'duel.auto_hand_enabled': true,
        'duel.auto_turn_order_enabled': true,
      });
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 844,
                  height: 390,
                  child: YgoSettingsDialog(
                    onClose: () {},
                    onOpenPreview: (_) {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(container.read(ygoSettingsProvider).autoHand, isTrue);
      expect(container.read(ygoSettingsProvider).autoTurnOrder, isTrue);

      await tester.tap(find.text('对局'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('自动猜拳'));
      await tester.tap(find.text('自动猜拳'));
      await tester.pumpAndSettle();

      expect(container.read(ygoSettingsProvider).autoHand, isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('duel.auto_hand_enabled'), isFalse);

      await tester.ensureVisible(find.text('自动选先后手'));
      await tester.tap(find.text('自动选先后手'));
      await tester.pumpAndSettle();
      expect(container.read(ygoSettingsProvider).autoTurnOrder, isFalse);
      expect(prefs.getBool('duel.auto_turn_order_enabled'), isFalse);
    });

    testWidgets('直接通过 provider 操作对局设置，并保留 extraActions', (tester) async {
      SharedPreferences.setMockInitialValues({});
      var actionTapped = false;
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 844,
                  height: 390,
                  child: YgoSettingsDialog(
                    extraActions: [
                      SettingsExtraAction(
                        label: '自定义入口',
                        icon: Icons.view_in_ar,
                        onTap: (_) => actionTapped = true,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('对局'));
      await tester.pumpAndSettle();
      // 等候厅分组把决斗场地项推到滚动区下方，先滚到可见再点。
      final monsterSwitch = find.text('自动选择怪兽卡片位置');
      await tester.ensureVisible(monsterSwitch);
      await tester.pumpAndSettle();
      await tester.tap(monsterSwitch);
      await tester.pump();
      expect(
        container.read(ygoSettingsProvider).autoMonsterPosition,
        isFalse,
        reason: '开关应直接写入 ygoSettingsProvider',
      );

      final action = find.text('自定义入口');
      await tester.ensureVisible(action);
      await tester.pumpAndSettle();
      expect(action, findsOneWidget);
      await tester.tap(action);
      expect(actionTapped, isTrue);
    });
  });
}
