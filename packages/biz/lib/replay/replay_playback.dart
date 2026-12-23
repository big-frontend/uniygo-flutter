import 'dart:async';
import 'dart:developer' as console;

import 'package:duelink/duelink.dart';
import 'package:flutter/foundation.dart';

import 'duel_recording.dart';

/// 录像播放控制器：按录制时的相对时间把消息逐条发送给回放服务。
///
/// 支持播放/暂停、单步、倍速；进度按已发送消息数展示。实际回放速度还受
/// 消息泵和场景演出影响，这里控制的是原始消息的投递节奏。
class ReplayPlayback extends ChangeNotifier {
  ReplayPlayback(this.recording) : _messages = List.of(recording.messages);

  static const Duration tickInterval = Duration(milliseconds: 16);
  static const List<double> speeds = [0.5, 1.0, 2.0, 4.0];

  final DuelRecording recording;
  final List<DuelRecordingMessage> _messages;
  void Function(YgoStocMsg message)? _emit;

  Timer? _timer;
  int _index = 0;
  double _elapsedMs = 0;
  bool _started = false;
  bool _playing = false;
  bool _finished = false;
  bool _disposed = false;
  double _speed = 1.0;

  int get currentIndex => _index;
  int get total => _messages.length;
  bool get isStarted => _started;
  bool get isPlaying => _playing;
  bool get isFinished => _finished;
  double get speed => _speed;
  int get positionMs =>
      _elapsedMs.round().clamp(0, recording.durationMs).toInt();
  int get durationMs => recording.durationMs;
  double get progress => _messages.isEmpty ? 1 : _index / _messages.length;

  void attach(void Function(YgoStocMsg message) emit) {
    _emit = emit;
  }

  void start() {
    if (_started) return;
    _started = true;
    _playing = true;
    _finished = false;
    _index = 0;
    _elapsedMs = 0;
    _emitDue();
    if (!_finished) {
      _timer = Timer.periodic(tickInterval, (_) => _tick());
    }
    notifyListeners();
  }

  void _tick() {
    if (!_playing || _finished) return;
    _elapsedMs += tickInterval.inMilliseconds * _speed;
    _emitDue();
    notifyListeners();
  }

  void _emitDue() {
    final emit = _emit;
    if (emit == null) return;
    while (_index < _messages.length &&
        _messages[_index].offsetMs <= _elapsedMs + 0.001) {
      final item = _messages[_index++];
      try {
        emit(item.decode());
      } catch (e) {
        console.log('ReplayPlayback decode skipped: $e');
      }
    }
    if (_index >= _messages.length) _finish();
  }

  void _finish() {
    _finished = true;
    _playing = false;
    _elapsedMs = recording.durationMs.toDouble();
    _timer?.cancel();
    _timer = null;
  }

  void pause() {
    if (!_playing) return;
    _playing = false;
    _timer?.cancel();
    _timer = null;
    notifyListeners();
  }

  void resume() {
    if (_playing || _finished) return;
    if (!_started) {
      start();
      return;
    }
    _playing = true;
    _timer = Timer.periodic(tickInterval, (_) => _tick());
    notifyListeners();
  }

  void togglePlay() {
    if (_finished) return;
    if (_playing) {
      pause();
    } else {
      resume();
    }
  }

  void setSpeed(double value) {
    final next = value.clamp(0.25, 8.0).toDouble();
    if ((next - _speed).abs() < 0.001) return;
    _speed = next;
    notifyListeners();
  }

  void cycleSpeed() {
    final index = speeds.indexWhere((s) => (s - _speed).abs() < 0.01);
    setSpeed(speeds[(index + 1) % speeds.length]);
  }

  /// 暂停并发送下一条录制消息（常用于排查关键回合前后状态）。
  void stepForward() {
    if (_finished || _index >= _messages.length) return;
    _started = true;
    if (_playing) {
      _playing = false;
      _timer?.cancel();
      _timer = null;
    }
    final item = _messages[_index++];
    _elapsedMs = item.offsetMs.toDouble();
    try {
      _emit?.call(item.decode());
    } catch (e) {
      console.log('ReplayPlayback step decode skipped: $e');
    }
    if (_index >= _messages.length) _finish();
    notifyListeners();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _playing = false;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    super.dispose();
  }
}
