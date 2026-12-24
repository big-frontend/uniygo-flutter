import 'dart:async';
import 'dart:typed_data';

import 'package:biz/replay/duel_recorder.dart';
import 'package:biz/replay/duel_recording.dart';
import 'package:biz/replay/duel_recording_store.dart';
import 'package:biz/replay/replay_duel_service.dart';
import 'package:biz/replay/replay_playback.dart';
import 'package:duelink/duelink.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resource_storage/ygo_storage.dart';

class _MemoryStorage implements YgoStorage {
  final Map<String, String> strings = {};
  final Map<String, List<int>> bytes = {};

  @override
  Future<String> get documentsPath async => '';

  @override
  Future<String?> readString(String path) async => strings[path];

  @override
  Future<void> writeString(String path, String content) async {
    strings[path] = content;
  }

  @override
  Future<Uint8List?> readBytes(String path) async {
    final value = bytes[path];
    return value == null ? null : Uint8List.fromList(value);
  }

  @override
  Future<void> writeBytes(String path, List<int> data) async {
    bytes[path] = data;
  }

  @override
  Future<bool> exists(String path) async =>
      strings.containsKey(path) || bytes.containsKey(path);

  @override
  Future<void> delete(String path) async {
    strings.remove(path);
    bytes.remove(path);
  }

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

YgoStocMsg _start({int playerType = 0}) => _game(
  MSG_START,
  MsgStart(
    playerType: playerType,
    life1: 8000,
    life2: 8000,
    deckSize1: 40,
    extraSize1: 15,
    deckSize2: 40,
    extraSize2: 15,
  ),
);

void main() {
  test('转为观众丢弃当前录像，重新参赛使用最新座位前缀', () async {
    final store = DuelRecordingStore(storage: _MemoryStorage());
    final recorder = DuelRecorder(store: store);
    recorder.onMessage(
      YgoStocMsg.typeChange(const StocTypeChange(isHost: false, selfType: 0)),
    );
    recorder.onMessage(_start());
    recorder.onMessage(
      YgoStocMsg.typeChange(const StocTypeChange(isHost: false, selfType: 7)),
    );
    recorder.finishIncomplete();
    await pumpEventQueue();
    expect(await store.list(), isEmpty);

    // 即使后续开始消息未带观众位，当前观众仍不能录制。
    recorder.onMessage(_start());
    recorder.finishIncomplete();
    await pumpEventQueue();
    expect(await store.list(), isEmpty);

    recorder.onMessage(
      YgoStocMsg.typeChange(const StocTypeChange(isHost: false, selfType: 1)),
    );
    recorder.onMessage(_start(playerType: 1));
    final rec = recorder.finishOnWin(
      didWin: true,
      selfName: '我',
      opponentName: '对手',
      winPlayer: 1,
      reason: 1,
      turnCount: 1,
    );
    expect(rec, isNotNull);
    final seats = rec!.messages.where((m) => m.protoId == STOC_TYPE_CHANGE);
    expect(seats, hasLength(1));
    expect(seats.single.decode().typeChange!.selfType, PlayerType.player2);
  });

  for (final enableAtStart in [false, true]) {
    test('录制开关关闭后不保存片段（初始开关=$enableAtStart）', () async {
      var enabled = enableAtStart;
      final store = DuelRecordingStore(storage: _MemoryStorage());
      final recorder = DuelRecorder(store: store, canRecord: () => enabled);
      recorder.onMessage(_start());
      enabled = !enableAtStart;
      if (enableAtStart) recorder.discardCurrent();
      recorder.onMessage(_game(MSG_WIN, const MsgWin(winPlayer: 0, reason: 1)));
      expect(
        recorder.finishOnWin(
          didWin: true,
          selfName: '我',
          opponentName: '对手',
          winPlayer: 0,
          reason: 1,
          turnCount: 1,
        ),
        isNull,
      );
      recorder.finishIncomplete();
      await pumpEventQueue();
      expect(await store.list(), isEmpty);
      enabled = true;
      recorder.onMessage(_start());
      recorder.onMessage(_game(MSG_WIN, const MsgWin(winPlayer: 0, reason: 1)));
      expect(
        recorder.finishOnWin(
          didWin: true,
          selfName: '我',
          opponentName: '对手',
          winPlayer: 0,
          reason: 1,
          turnCount: 1,
        ),
        isNotNull,
      );
      await pumpEventQueue();
      expect(await store.list(), hasLength(1));
    });
  }

  for (final playerType in [0x07, 0x10, 0x11]) {
    test('观众身份 $playerType 不生成完成或未完成录像', () async {
      final store = DuelRecordingStore(storage: _MemoryStorage());
      final recorder = DuelRecorder(store: store);
      recorder.onMessage(_start(playerType: playerType));
      recorder.onMessage(_game(MSG_WIN, const MsgWin(winPlayer: 0, reason: 1)));
      expect(
        recorder.finishOnWin(
          didWin: false,
          selfName: '观众',
          opponentName: '对手',
          winPlayer: 0,
          reason: 1,
          turnCount: 1,
        ),
        isNull,
      );
      recorder.finishIncomplete();
      await pumpEventQueue();
      expect(await store.list(), isEmpty);
    });
  }

  test('录像 JSON 往返保留消息与元数据', () {
    final msg = _start();
    final rec = DuelRecording(
      id: 'test-1',
      title: '青眼 vs 黑魔导',
      createdAt: DateTime(2026, 12, 23, 12),
      durationMs: 1234,
      selfName: '青眼',
      opponentName: '黑魔导',
      didWin: true,
      finished: true,
      isObserver: false,
      winPlayer: 0,
      reason: 1,
      turnCount: 3,
      messages: [
        DuelRecordingMessage(
          protoId: msg.protoId,
          payload: msg.encode(),
          offsetMs: 0,
        ),
      ],
    );
    final decoded = DuelRecording.fromJson(rec.toJson());
    expect(decoded.id, 'test-1');
    expect(decoded.title, '青眼 vs 黑魔导');
    expect(decoded.durationMs, 1234);
    expect(decoded.didWin, isTrue);
    expect(decoded.resultLabel, '胜利');
    expect(decoded.messages.single.decode().gameMsg?.func, MSG_START);
  });

  test('DuelRecordingStore 保存、列表、删除', () async {
    final storage = _MemoryStorage();
    final store = DuelRecordingStore(storage: storage);
    final now = DateTime(2026, 12, 23, 12);
    final old = DuelRecording(
      id: 'old',
      title: '旧录像',
      createdAt: now.subtract(const Duration(minutes: 5)),
      durationMs: 100,
      selfName: 'A',
      opponentName: 'B',
      didWin: false,
      finished: true,
      turnCount: 1,
      messages: [
        DuelRecordingMessage(
          protoId: _start().protoId,
          payload: _start().encode(),
          offsetMs: 0,
        ),
      ],
    );
    final fresh = DuelRecording(
      id: 'fresh',
      title: '新录像',
      createdAt: now,
      durationMs: 200,
      selfName: 'C',
      opponentName: 'D',
      didWin: true,
      finished: true,
      turnCount: 2,
      messages: old.messages,
    );
    await store.save(old);
    await store.save(fresh);
    final list = await store.list();
    expect(list.map((e) => e.id), ['fresh', 'old']);
    expect((await store.load('fresh'))?.title, '新录像');
    await store.delete('fresh');
    expect((await store.list()).map((e) => e.id), ['old']);
  });

  test('DuelRecorder 按局采集 MSG_START 到 MSG_WIN', () async {
    final store = DuelRecordingStore(storage: _MemoryStorage());
    final recorder = DuelRecorder(store: store, roomName: '测试房间');
    recorder.onMessage(YgoStocMsg.joinGame(const StocJoinGame()));
    recorder.onMessage(
      YgoStocMsg.typeChange(const StocTypeChange(isHost: true, selfType: 0)),
    );
    recorder.onMessage(
      YgoStocMsg.hsPlayerEnter(const StocHsPlayerEnter(name: '我', pos: 0)),
    );
    recorder.onMessage(
      YgoStocMsg.hsPlayerEnter(const StocHsPlayerEnter(name: '对手', pos: 1)),
    );
    recorder.onMessage(_start());
    await Future<void>.delayed(const Duration(milliseconds: 4));
    recorder.onMessage(_game(MSG_WIN, const MsgWin(winPlayer: 0, reason: 1)));
    final rec = recorder.finishOnWin(
      didWin: true,
      selfName: '我',
      opponentName: '对手',
      winPlayer: 0,
      reason: 1,
      turnCount: 2,
    );
    expect(rec, isNotNull);
    expect(rec!.finished, isTrue);
    expect(rec.messages.length, 6);
    expect(rec.messages.first.decode().protoId, STOC_JOIN_GAME);
    expect(rec.messages[4].decode().gameMsg?.func, MSG_START);
    expect(rec.messages.last.decode().gameMsg?.func, MSG_WIN);
    await Future<void>.delayed(const Duration(milliseconds: 1));
    final saved = await store.list();
    expect(saved, hasLength(1));
    expect(saved.single.id, rec.id);
    expect(saved.single.title, '我 vs 对手');
    expect(saved.single.resultLabel, '胜利');
  });

  test('ReplayPlayback 支持暂停、单步与倍速', () {
    fakeAsync((async) {
      final msg1 = _start();
      final msg2 = _game(MSG_WIN, const MsgWin(winPlayer: 0, reason: 1));
      final rec = DuelRecording(
        id: 'pb',
        title: '回放',
        createdAt: DateTime(2026, 12, 23),
        durationMs: 1000,
        selfName: '我',
        opponentName: '对手',
        didWin: true,
        finished: true,
        turnCount: 1,
        messages: [
          DuelRecordingMessage(
            protoId: msg1.protoId,
            payload: msg1.encode(),
            offsetMs: 0,
          ),
          DuelRecordingMessage(
            protoId: msg2.protoId,
            payload: msg2.encode(),
            offsetMs: 1000,
          ),
        ],
      );
      final playback = ReplayPlayback(rec);
      final emitted = <YgoStocMsg>[];
      playback.attach((message) => emitted.add(message));
      playback.start();
      expect(emitted, hasLength(1));
      expect(playback.isPlaying, isTrue);
      async.elapse(const Duration(milliseconds: 512));
      expect(emitted, hasLength(1));
      playback.pause();
      async.elapse(const Duration(seconds: 2));
      expect(emitted, hasLength(1));
      playback.stepForward();
      expect(emitted, hasLength(2));
      expect(emitted.last.gameMsg?.func, MSG_WIN);
      expect(playback.isFinished, isTrue);
      expect(playback.isPlaying, isFalse);
      expect(playback.progress, 1);
      playback.dispose();
    });
  });

  test('ReplayPlayback 倍速影响投递时间', () {
    fakeAsync((async) {
      final start = _start();
      final win = _game(MSG_WIN, const MsgWin(winPlayer: 0, reason: 1));
      final rec = DuelRecording(
        id: 'speed',
        title: '倍速',
        createdAt: DateTime(2026, 12, 23),
        durationMs: 1000,
        selfName: '',
        opponentName: '',
        didWin: true,
        finished: true,
        turnCount: 1,
        messages: [
          DuelRecordingMessage(
            protoId: start.protoId,
            payload: start.encode(),
            offsetMs: 0,
          ),
          DuelRecordingMessage(
            protoId: win.protoId,
            payload: win.encode(),
            offsetMs: 1000,
          ),
        ],
      );
      final emitted = <YgoStocMsg>[];
      final playback = ReplayPlayback(rec)..attach(emitted.add);
      playback.setSpeed(2);
      playback.start();
      async.elapse(const Duration(milliseconds: 512));
      expect(emitted, hasLength(2));
      playback.dispose();
    });
  });

  test('ReplayDuelService 通过 BaseDuelService 重放消息并推进阶段', () {
    fakeAsync((async) {
      final start = _start();
      final win = _game(MSG_WIN, const MsgWin(winPlayer: 0, reason: 1));
      final rec = DuelRecording(
        id: 'svc',
        title: '服务',
        createdAt: DateTime(2026, 12, 23),
        durationMs: 100,
        selfName: '',
        opponentName: '',
        didWin: true,
        finished: true,
        turnCount: 1,
        messages: [
          DuelRecordingMessage(
            protoId: YgoStocMsg.joinGame(const StocJoinGame()).protoId,
            payload: YgoStocMsg.joinGame(const StocJoinGame()).encode(),
            offsetMs: 0,
          ),
          DuelRecordingMessage(
            protoId: YgoStocMsg.typeChange(
              const StocTypeChange(isHost: true, selfType: 0),
            ).protoId,
            payload: YgoStocMsg.typeChange(
              const StocTypeChange(isHost: true, selfType: 0),
            ).encode(),
            offsetMs: 0,
          ),
          DuelRecordingMessage(
            protoId: YgoStocMsg.hsPlayerEnter(
              const StocHsPlayerEnter(name: '我', pos: 0),
            ).protoId,
            payload: YgoStocMsg.hsPlayerEnter(
              const StocHsPlayerEnter(name: '我', pos: 0),
            ).encode(),
            offsetMs: 0,
          ),
          DuelRecordingMessage(
            protoId: YgoStocMsg.hsPlayerEnter(
              const StocHsPlayerEnter(name: '对手', pos: 1),
            ).protoId,
            payload: YgoStocMsg.hsPlayerEnter(
              const StocHsPlayerEnter(name: '对手', pos: 1),
            ).encode(),
            offsetMs: 0,
          ),
          DuelRecordingMessage(
            protoId: start.protoId,
            payload: start.encode(),
            offsetMs: 10,
          ),
          DuelRecordingMessage(
            protoId: win.protoId,
            payload: win.encode(),
            offsetMs: 110,
          ),
        ],
      );
      final playback = ReplayPlayback(rec);
      final service = ReplayDuelService(playback);
      final messages = <YgoStocMsg>[];
      final stages = <RoomStage>[];
      final sub1 = service.onServerMessage.listen(messages.add);
      final sub2 = service.onRoomStageChange.listen(stages.add);
      unawaited(service.connect(Uri.parse('replay://local')));
      async.flushMicrotasks();
      async.elapse(const Duration(seconds: 1));
      async.flushMicrotasks();
      expect(stages.any((s) => s is RoomInLobby), isTrue);
      final inDuel = stages.whereType<RoomInDuel>().first;
      expect(inDuel.players.map((p) => p.name), ['我', '对手']);
      expect(
        messages.where((m) => m.gameMsg != null).map((m) => m.gameMsg?.func),
        [MSG_START, MSG_WIN],
      );
      sub1.cancel();
      sub2.cancel();
      unawaited(service.disconnect());
      playback.dispose();
    });
  });
}
