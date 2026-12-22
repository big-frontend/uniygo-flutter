import 'dart:async';
import 'dart:typed_data';
import 'package:cardlive/src/widgets/stage_audio.dart';
import 'package:cardlive/src/stage/summon/stage_entrance.dart';
import 'package:flutter_test/flutter_test.dart';

class _Output implements StageAudioOutput {
  int previews = 0, ambients = 0, summons = 0, roars = 0, disposed = 0;
  bool fail = false;
  Completer<void>? pending;
  final sounds = <EntranceSound>[];
  @override
  Future<void> cue(EntranceSound sound) async {
    sounds.add(sound);
  }

  final muted = <bool>[];
  @override
  Future<void> preview() async {
    previews++;
    if (fail) throw StateError('offline');
    await pending?.future;
  }

  @override
  Future<void> ambient() async {
    ambients++;
  }

  @override
  Future<void> summon() async {
    summons++;
  }

  @override
  Future<void> roar() async {
    roars++;
  }

  @override
  Future<void> music(Uint8List bytes, String mime) async {}
  @override
  Future<void> volumes(bool value) async {
    muted.add(value);
  }

  @override
  Future<void> dispose() async {
    disposed++;
  }
}

void main() {
  test('默认试听只启动一次，音效按登台实例去重', () async {
    final output = _Output();
    final audio = StageAudio(output: output);
    await audio.start();
    await audio.start();
    await audio.onSummon(1);
    await audio.onSummon(1);
    await audio.onSummon(2);
    expect(output.previews, 1);
    expect(output.summons, 2);
    await audio.toggleMute();
    await audio.toggleMute();
    expect(output.muted, [true, false]);
    audio.dispose();
    await Future<void>.delayed(Duration.zero);
    expect(output.disposed, 1);
  });
  test('咆哮可重复触发，退出后停止响应', () async {
    final output = _Output();
    final audio = StageAudio(output: output);
    await audio.onRoar();
    await audio.onRoar();
    audio.dispose();
    await audio.onRoar();
    expect(output.roars, 2);
    expect(output.summons, 0);
  });
  test('连续召雷弹分别播放，销毁后不再播放', () async {
    final output = _Output();
    final audio = StageAudio(output: output);
    await audio.onCue(EntranceSound.thunder);
    await audio.onCue(EntranceSound.thunder);
    audio.dispose();
    await audio.onCue(EntranceSound.blast);
    expect(output.sounds, [EntranceSound.thunder, EntranceSound.thunder]);
  });
  test('网络音乐加载不阻塞召唤音效', () async {
    final output = _Output()..pending = Completer<void>();
    final audio = StageAudio(output: output);
    final start = audio.start();
    await Future<void>.delayed(Duration.zero);
    await audio.onSummon(1);
    expect(output.summons, 1);
    output.pending!.complete();
    await start;
    audio.dispose();
  });
  test('试听不可达时播放本地氛围音乐，退出后不再响应声音', () async {
    final output = _Output()..fail = true;
    final audio = StageAudio(output: output);
    await audio.start();
    expect(output.ambients, 1);
    expect(audio.title, contains('离线'));
    audio.dispose();
    await audio.onSummon(1);
    expect(output.summons, 0);
  });
}
