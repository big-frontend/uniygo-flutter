import 'package:flutter/foundation.dart';

import '../monster_catalog.dart';
import 'stage_venue_layout.dart';

class StageFullException implements Exception {
  @override
  String toString() => StageVenueLayout.fullMessage;
}

enum StageActorStatus { loading, ready, failed }

/// 一张卡在舞台上只有一个实例，退场后可以再次登台。
class StageActor {
  StageActor._(this.id, this.monster, this.slot);

  final int id;
  final int slot;
  final LiveMonster monster;
  StageActorStatus _status = StageActorStatus.loading;
  String? _error;
  StageActorStatus get status => _status;
  String? get error => _error;
}

/// 舞台成员的生命周期，与 GPU 和组件挂载状态无关。
class StageController extends ChangeNotifier {
  final List<StageActor> _actors = [];
  int _nextId = 1;
  int? _selectedId;
  int? _focusedId;
  List<StageActor> get actors => List.unmodifiable(_actors);
  bool get isFull => _actors.length >= StageVenueLayout.capacity;
  int? get selectedId => _selectedId;
  int? get focusedId => _focusedId;

  StageActor add(LiveMonster monster) {
    final existing = _actors
        .where((a) => a.monster.code == monster.code)
        .firstOrNull;
    if (existing != null) return existing;
    if (isFull) throw StageFullException();
    final occupied = _actors.map((a) => a.slot).toSet();
    final slot = List.generate(
      StageVenueLayout.capacity,
      (i) => i,
    ).firstWhere((i) => !occupied.contains(i));
    final actor = StageActor._(_nextId++, monster, slot);
    _actors.add(actor);
    _selectedId = actor.id;
    notifyListeners();
    return actor;
  }

  bool contains(StageActor actor) => _actors.contains(actor);

  void select(int id) {
    if (_selectedId == id || !_actors.any((a) => a.id == id)) return;
    _selectedId = id;
    notifyListeners();
  }

  void focus(int id) {
    if (!_actors.any((a) => a.id == id)) return;
    _focusedId = id;
    _selectedId = id;
    notifyListeners();
  }

  void resetFocus() {
    _focusedId = null;
    notifyListeners();
  }

  void remove(int id) {
    if (!_actors.any((a) => a.id == id)) return;
    _actors.removeWhere((a) => a.id == id);
    if (_focusedId == id) _focusedId = null;
    if (_selectedId == id) _selectedId = _actors.lastOrNull?.id;
    notifyListeners();
  }

  void clear() {
    if (_actors.isEmpty) return;
    _actors.clear();
    _focusedId = null;
    _selectedId = null;
    notifyListeners();
  }

  void markReady(StageActor actor) {
    if (!contains(actor)) return;
    actor._status = StageActorStatus.ready;
    actor._error = null;
    notifyListeners();
  }

  void markFailed(StageActor actor, String error) {
    if (!contains(actor)) return;
    actor._status = StageActorStatus.failed;
    actor._error = error;
    notifyListeners();
  }

  void retry(int id) {
    final actor = _actors.where((a) => a.id == id).firstOrNull;
    if (actor == null || actor.status != StageActorStatus.failed) return;
    actor._status = StageActorStatus.loading;
    actor._error = null;
    notifyListeners();
  }
}
