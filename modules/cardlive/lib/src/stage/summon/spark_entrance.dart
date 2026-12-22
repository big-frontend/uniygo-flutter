import 'dart:math' as math;

import 'package:flutter_scene/scene.dart' as s;
import 'package:vector_math/vector_math.dart' as v;

import '../../nodes/effects/spark_weapon_node.dart';
import '../stage_venue_layout.dart';
import 'stage_entrance.dart';

/// 从右侧阶梯过道出发，沿两排召唤位之间的通道走到目标前方。
class SparkRoute {
  final v.Vector3 slot;
  late final List<v.Vector3> points;
  late final double distance;
  late final int cycles;
  late final double walkingTime;
  SparkRoute(this.slot) {
    final aisle = slot.z < -4 ? -8.2 : .9;
    final lane = slot.z + StageVenueLayout.rowGap / 2;
    points = [
      v.Vector3(-17.3, .16, aisle),
      v.Vector3(-16.52, .16, aisle),
      v.Vector3(-16.28, -.21, aisle),
      v.Vector3(-14.9, -.21, aisle),
      v.Vector3(-14.62, -.58, aisle),
      v.Vector3(-13.25, -.58, aisle),
      v.Vector3(-12.7, .04, aisle),
      v.Vector3(-12.20, .04, lane),
      v.Vector3(slot.x - .68, .04, lane),
      v.Vector3(slot.x, .04, lane - .62),
      slot,
    ];
    distance = _length();
    cycles = (distance / 1.36).round();
    walkingTime = cycles / 1.65;
  }

  double _length() {
    var total = 0.0;
    for (var i = 1; i < points.length; i++) {
      total += points[i].distanceTo(points[i - 1]);
    }
    return total;
  }

  v.Vector3 at(double t) {
    var along = (t / walkingTime).clamp(0.0, 1.0) * distance;
    for (var i = 1; i < points.length; i++) {
      final a = points[i - 1], b = points[i];
      final length = a.distanceTo(b);
      if (along <= length) return a + (b - a) * (along / length);
      along -= length;
    }
    return slot.clone();
  }

  double heading(double t) {
    final d = at(t + .36) - at(t - .36);
    final turn = entranceEase(t, walkingTime - .68, walkingTime);
    return math.atan2(d.x, d.z) * (1 - turn);
  }
}

/// 枪在握把处生成，抬起时显形，电弧沿实际枪口的世界轴线射出。
class SparkEntrance extends StageEntrance {
  final SparkRoute route;
  final s.Node grip;
  late final SparkWeaponNode _weapon;

  SparkEntrance(this.grip, v.Vector3 slot) : route = SparkRoute(slot) {
    _weapon = SparkWeaponNode();
    effects.add(_weapon);
  }

  @override
  double get duration => route.walkingTime + 3;
  @override
  late final List<(double, EntranceSound)> sounds = [
    (route.walkingTime + 1.55, EntranceSound.thunder),
  ];
  @override
  double get arrivalTime => route.walkingTime - .35;

  @override
  ({String name, double time}) motion(double t) => t < route.walkingTime
      ? (name: 'Walk', time: (t / route.walkingTime * route.cycles) % 1)
      : (name: 'Raise', time: t - route.walkingTime);

  @override
  v.Matrix4 transform(double t, v.Vector3 slot) {
    final foot = route.at(t);
    if (t < route.walkingTime) {
      foot.y += .046 * math.pow(math.sin(motion(t).time * math.pi * 2), 2);
    }
    return v.Matrix4.translation(foot - slot)
      ..rotateY(route.heading(t) + math.pi);
  }

  @override
  void tickEffects(double t, v.Vector3 slot) {
    final u = t - route.walkingTime;
    effects.visible = _weapon.update(grip, u);
  }

  @override
  StageShot shot(double t, v.Vector3 slot) {
    final f = entranceEase(t, route.walkingTime - 1, route.walkingTime + 1);
    final target = route.at(t) + v.Vector3(0, 1.2 + .26 * f, 0);
    return (
      target: target,
      yaw: .53 - 1.27 * f,
      pitch: .30 - .22 * f,
      radius: 6.65 - 1.68 * f,
    );
  }
}