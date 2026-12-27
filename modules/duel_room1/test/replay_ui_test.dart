import 'package:biz/duel/field/inspector_provider.dart';
import 'package:biz/duel/field/select_provider.dart';
import 'package:biz/duel/states/field_card.dart';
import 'dart:typed_data';

import 'package:biz/replay/duel_recording.dart';
import 'package:biz/replay/duel_recording_store.dart';
import 'package:biz/replay/replay_playback.dart';
import 'package:biz/service_loader.registrations.g.dart';
import 'package:biz/ygo_sound_service.dart';
import 'package:duelink/duelink.dart';
import 'package:duel_room1/field/duel_field_page.dart';
import 'package:duel_room1/replay/replay_controls.dart';
import 'package:duel_room1/replay/replay_controls_overlay.dart';
import 'package:duel_room1/replay/replay_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resource_storage/ygo_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemoryStorage implements YgoStorage {
  final Map<String, String> strings = {};

  @override
  Future<String> get documentsPath async => '';

  @override
  Future<String?> readString(String path) async => strings[path];

  @override
  Future<void> writeString(String path, String content) async {
    strings[path] = content;
  }

  @override
  Future<Uint8List?> readBytes(String path) async => null;

  @override
  Future<void> writeBytes(String path, List<int> data) async {}

  @override
  Future<bool> exists(String path) async => strings.containsKey(path);

  @override
  Future<void> delete(String path) async => strings.remove(path);

  @override
  Future<List<String>> list(String dirPath) async {
    final prefix = '$dirPath/';
    return strings.keys
        .where((key) => key.startsWith(prefix))
        .map((key) => key.substring(prefix.length))
        .toList();
  }

  @override
  Future<void> createDir(String dirPath) async {}
}

YgoStocMsg _game(int func, Object inner) =>
    YgoStocMsg.gameMsg(StocGameMessage(func: func, innerMsg: inner));

DuelRecording _recording(String id, String title) {
  final start = _game(
    MSG_START,
    MsgStart(
      playerType: 0,
      life1: 8000,
      life2: 8000,
      deckSize1: 40,
      extraSize1: 15,
      deckSize2: 40,
      extraSize2: 15,
    ),
  );
  return DuelRecording(
    id: id,
    title: title,
    createdAt: DateTime(2026, 12, 23, 12),
    durationMs: 1000,
    selfName: '我',
    opponentName: '对手',
    didWin: true,
    finished: true,
    turnCount: 2,
    messages: [
      DuelRecordingMessage(
        protoId: start.protoId,
        payload: start.encode(),
        offsetMs: 0,
      ),
      DuelRecordingMessage(
        protoId: _game(MSG_WIN, const MsgWin(winPlayer: 0, reason: 1)).protoId,
        payload: _game(MSG_WIN, const MsgWin(winPlayer: 0, reason: 1)).encode(),
        offsetMs: 1000,
      ),
    ],
  );
}

void main() {
  testWidgets('录像列表展示、删除并刷新为空态', (tester) async {
    final storage = _MemoryStorage();
    final store = DuelRecordingStore(storage: storage);
    await store.save(_recording('a', '青眼 vs 黑魔导'));
    await store.save(_recording('b', '英雄 vs 电子龙'));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [duelRecordingStoreProvider.overrideWithValue(store)],
        child: const MaterialApp(home: ReplayListPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('青眼 vs 黑魔导'), findsOneWidget);
    expect(find.text('英雄 vs 电子龙'), findsOneWidget);
    expect(find.text('胜利'), findsNWidgets(2));

    await tester.tap(find.byKey(const ValueKey('replay-delete-a')));
    await tester.pumpAndSettle();
    expect(find.text('删除录像'), findsOneWidget);
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('青眼 vs 黑魔导'), findsNothing);
    expect(find.text('英雄 vs 电子龙'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('replay-delete-b')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('暂无录像'), findsOneWidget);
  });

  testWidgets('回放控制条支持单步、倍速、重播', (tester) async {
    final recording = _recording('ctrl', '控制条');
    final playback = ReplayPlayback(recording);
    playback.attach((_) {});
    var restarted = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: ReplayControlsBar(
              playback: playback,
              onRestart: () => restarted++,
            ),
          ),
        ),
      ),
    );
    expect(find.textContaining('0/2'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('replay-toggle')));
    await tester.pump();
    expect(playback.isPlaying, isTrue);
    expect(find.textContaining('1/2'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('replay-speed')));
    await tester.pump();
    expect(playback.speed, 2.0);

    await tester.tap(find.byKey(const ValueKey('replay-step')));
    await tester.pump();
    expect(playback.isFinished, isTrue);
    expect(find.textContaining('2/2'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('replay-toggle')));
    await tester.pump();
    expect(restarted, 1);
    playback.dispose();
  });

  testWidgets('拖动浮层不拦截场地，按钮和进度更新保留位置，小窗口仍完整可见', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final playback = ReplayPlayback(_recording('drag', '拖动控制器'));
    playback.attach((_) {});
    var fieldTaps = 0;
    var restarted = 0;
    var closed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => fieldTaps++,
                  child: const SizedBox.expand(),
                ),
              ),
              Positioned.fill(
                child: ReplayControlsOverlay(
                  playback: playback,
                  onRestart: () => restarted++,
                  onClose: () => closed++,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tapAt(const Offset(780, 100));
    await tester.pump();
    expect(fieldTaps, 1, reason: '控制器外的场地仍可交互');
    final controls = find.byType(ReplayControlsBar);
    final initial = tester.getRect(controls);
    await tester.drag(find.byTooltip('拖动回放控制器'), const Offset(300, 100));
    await tester.pump();
    final moved = tester.getRect(controls);
    expect(moved.left - initial.left, closeTo(300, 1));
    expect(moved.top - initial.top, closeTo(100, 1));
    await tester.tap(find.byKey(const ValueKey('replay-toggle')));
    await tester.pump(const Duration(milliseconds: 50));
    expect(playback.isPlaying, isTrue);
    expect(tester.getRect(controls).topLeft, moved.topLeft);
    await tester.tap(find.byKey(const ValueKey('replay-speed')));
    await tester.pump();
    expect(playback.speed, 2);
    expect(tester.getRect(controls).topLeft, moved.topLeft);
    await tester.drag(find.byTooltip('拖动回放控制器'), const Offset(2000, 2000));
    await tester.pump();
    await tester.binding.setSurfaceSize(const Size(240, 180));
    await tester.pump();
    final resized = tester.getRect(controls);
    expect(resized.left, greaterThanOrEqualTo(0));
    expect(resized.top, greaterThanOrEqualTo(0));
    expect(resized.right, lessThanOrEqualTo(240));
    expect(resized.bottom, lessThanOrEqualTo(180));
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const ValueKey('replay-restart')));
    await tester.tap(find.byKey(const ValueKey('replay-close')));
    await tester.pump();
    expect(restarted, 1);
    expect(closed, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    playback.dispose();
  });

  testWidgets('回放页用录像消息驱动场地并显示可拖动控制条', (tester) async {
    SharedPreferences.setMockInitialValues({});
    registerAllServices();
    YgoSoundService.enabled = false;
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final recording = _recording('page', '回放页面');
    await tester.pumpWidget(
      MaterialApp(home: ReplayPage(recording: recording)),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    expect(find.byType(DuelFieldPage), findsOneWidget);
    final field = find.byType(DuelFieldPage);
    final scope = ProviderScope.containerOf(tester.element(field));
    final selectBeforeTap = scope.read(selectProvider);
    final dynamic fieldState = tester.state(field);
    fieldState.handleHandCardTap(0, 1001);
    fieldState.handleHandCardSecondaryTap(0, 1001);
    const fieldCard = FieldCard(
      code: 1001,
      controller: 0,
      zone: 4,
      sequence: 0,
      position: 1,
    );
    fieldState.handleFieldCardTap(fieldCard, 1001);
    fieldState.handleFieldCardSecondaryTap(fieldCard, 1001);
    fieldState.inspectCard(1001);
    fieldState.handleZoneInspect('self_grave');
    fieldState.inspectMultiCardCard(0, 1001);
    fieldState.handlePhaseTap(5);
    expect(scope.read(inspectorProvider).showInspector, isFalse);
    expect(scope.read(inspectorProvider).multiCardKey, isNull);
    expect(scope.read(selectProvider), same(selectBeforeTap));

    expect(find.byKey(const ValueKey('replay-toggle')), findsOneWidget);
    expect(find.byKey(const ValueKey('replay-speed')), findsOneWidget);
    final controls = find.byType(ReplayControlsBar);
    final initialRect = tester.getRect(controls);
    expect(initialRect.top, greaterThan(96));
    expect(initialRect.bottom, lessThan(800 - 96), reason: '初始位置避开双方手牌');
    final progress = find.descendant(
      of: controls,
      matching: find.byType(LinearProgressIndicator),
    );
    await tester.drag(progress, const Offset(180, -120));
    await tester.pump();
    final movedRect = tester.getRect(controls);
    expect(movedRect.left - initialRect.left, closeTo(180, 1));
    expect(movedRect.top - initialRect.top, closeTo(-120, 1));
    await tester.drag(progress, const Offset(-2000, -2000));
    await tester.pump();
    final topLeftRect = tester.getRect(controls);
    expect(topLeftRect.left, greaterThanOrEqualTo(0));
    expect(topLeftRect.top, greaterThanOrEqualTo(0));
    await tester.drag(progress, const Offset(2000, 2000));
    await tester.pump();
    final bottomRightRect = tester.getRect(controls);
    expect(bottomRightRect.right, lessThanOrEqualTo(1280));
    expect(bottomRightRect.bottom, lessThanOrEqualTo(800));
    // 让场地进入提示等一次性动画计时器走完，避免测试结束时残留 Timer。
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
