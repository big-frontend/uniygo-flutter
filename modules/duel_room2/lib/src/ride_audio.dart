import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

enum RideCue {
  select(.34),
  drive(.52),
  effect(.46),
  boost(.58),
  recover(.4),
  summon(.62),
  synchro(.66),
  battle(.54),
  strike(.72),
  win(.72);

  const RideCue(this.volume);
  final double volume;
  String get asset => 'packages/duel_room2/assets/sounds/$name.wav';
}

/// Keep short hand feedback from cutting off a summon or an impact.
class RideAudio {
  final _hand = _Channel();
  final _action = _Channel();

  void play(RideCue cue) => (cue == RideCue.select ? _hand : _action).play(cue);

  void stop() {
    _hand.stop();
    _action.stop();
  }

  void dispose() {
    _hand.dispose();
    _action.dispose();
  }
}

class _Channel {
  // AudioCache copies assets to a temporary directory per instance.
  static final _cache = AudioCache(prefix: '');
  AudioPlayer? _player;
  Future<void> _pending = Future.value();
  int _generation = 0;

  // Serialize native calls, discarding obsolete taps and late loads after exit.
  void _run(Future<void> Function() action) {
    _pending = _pending.then((_) => action()).catchError((Object error) {
      debugPrint('R2 音效播放失败 $error');
    });
  }

  void play(RideCue cue) {
    final ticket = ++_generation;
    _run(() async {
      if (ticket != _generation) return;
      final player = _player ??= (AudioPlayer()
        ..positionUpdater = null
        ..audioCache = _cache);
      await player.stop();
      if (ticket != _generation) return;
      await player.setSource(AssetSource(cue.asset));
      if (ticket != _generation) return;
      await player.setVolume(cue.volume);
      if (ticket == _generation) await player.resume();
    });
  }

  void stop() {
    _generation++;
    _run(() async => _player?.stop());
  }

  void dispose() {
    _generation++;
    _run(() async => _player?.dispose());
  }
}
