import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import '../stage/summon/stage_entrance.dart';

const stagePreviewTrackUrl =
    'https://music.apple.com/jp/album/6810162424?i=6810162436';
const stagePreviewAudioUrl =
    'https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview211/v4/94/47/fd/9447fdeb-1f0b-cce2-df50-bb2ccd82c82b/mzaf_16762893395703768339.plus.aac.p.m4a';

abstract interface class StageAudioOutput {
  Future<void> preview();
  Future<void> ambient();
  Future<void> summon();
  Future<void> roar();
  Future<void> cue(EntranceSound sound);
  Future<void> music(Uint8List bytes, String mime);
  Future<void> volumes(bool muted);
  Future<void> dispose();
}

class PlayerStageAudioOutput implements StageAudioOutput {
  final _bgm = AudioPlayer()..audioCache = AudioCache(prefix: '');
  final _effects = List.generate(
    4,
    (_) => AudioPlayer()..audioCache = AudioCache(prefix: ''),
  );
  int _next = 0;
  bool _muted = false;
  @override
  Future<void> preview() async {
    await _bgm.setReleaseMode(ReleaseMode.loop);
    await _bgm
        .play(UrlSource(stagePreviewAudioUrl), volume: _muted ? 0 : 0.3)
        .timeout(const Duration(seconds: 10));
  }

  @override
  Future<void> ambient() async {
    await _bgm.setReleaseMode(ReleaseMode.loop);
    await _bgm.play(
      AssetSource('packages/cardlive/assets/sounds/venue_ambient.wav'),
      volume: _muted ? 0 : 0.25,
    );
  }

  @override
  Future<void> summon() => _effect('summon');

  @override
  Future<void> roar() => _effect('roar');

  @override
  Future<void> cue(EntranceSound sound) => _effect(sound.name);

  Future<void> _effect(String name) async {
    final player = _effects[_next++ % _effects.length];
    await player.stop();
    await player.play(
      AssetSource('packages/cardlive/assets/sounds/$name.wav'),
      volume: _muted ? 0 : 0.8,
    );
  }

  @override
  Future<void> music(Uint8List bytes, String mime) async {
    await _bgm.setReleaseMode(ReleaseMode.loop);
    await _bgm.play(
      BytesSource(bytes, mimeType: mime),
      volume: _muted ? 0 : 0.35,
    );
  }

  @override
  Future<void> volumes(bool muted) async {
    _muted = muted;
    await _bgm.setVolume(muted ? 0 : 0.35);
    for (final player in _effects) {
      await player.setVolume(muted ? 0 : 0.8);
    }
  }

  @override
  Future<void> dispose() async {
    await Future.wait([_bgm.dispose(), ..._effects.map((p) => p.dispose())]);
  }
}

/// 音效去重跟随实际显现的实例 ID，失败重试和视口重建都不会重复播放。
class StageAudio extends ChangeNotifier {
  StageAudio({StageAudioOutput? output})
    : _output = output ?? PlayerStageAudioOutput();
  final StageAudioOutput _output;
  final _heard = <int>{};
  Future<void> _queue = Future.value();
  Future<void> _effectQueue = Future.value();
  bool _disposed = false;
  bool muted = false;
  String title = '熱き決闘者たち · Apple Music 30 秒试听';
  String? error;
  bool _started = false;
  Future<void> _run(Future<void> Function() work, {bool effect = false}) {
    final result = (effect ? _effectQueue : _queue).then((_) async {
      if (_disposed) return;
      try {
        await work();
        error = null;
      } catch (e) {
        error = '音频播放失败，请重试';
        debugPrint('CardLive audio: $e');
      }
      if (!_disposed) notifyListeners();
    });
    if (effect) {
      _effectQueue = result;
    } else {
      _queue = result;
    }
    return result;
  }

  Future<void> start() {
    if (_started) return _queue;
    _started = true;
    return playPreview();
  }

  Future<void> playPreview() => _run(() async {
    try {
      await _output.preview();
      title = '熱き決闘者たち · Apple Music 30 秒试听';
    } catch (_) {
      await _output.ambient();
      title = '熱き決闘者たち · 30 秒试听（离线）';
    }
  });

  Future<void> onSummon(int id) {
    if (_disposed || !_heard.add(id)) return _queue;
    return _run(_output.summon, effect: true);
  }

  Future<void> onCue(EntranceSound sound) =>
      _run(() => _output.cue(sound), effect: true);

  Future<void> onRoar() => _run(_output.roar, effect: true);

  Future<void> loadMusic(Uint8List bytes, String name, String mime) =>
      _run(() async {
        await _output.music(bytes, mime);
        title = name;
      });
  Future<void> toggleMute() => _run(() async {
    muted = !muted;
    await _output.volumes(muted);
  });
  @override
  void dispose() {
    _disposed = true;
    unawaited(
      Future.wait([
        _queue,
        _effectQueue,
      ]).then((_) => _output.dispose()).catchError((Object e) {
        debugPrint('CardLive audio dispose: $e');
      }),
    );
    super.dispose();
  }
}
