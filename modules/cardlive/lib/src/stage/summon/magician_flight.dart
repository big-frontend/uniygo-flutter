import 'dart:math' as math;

import 'package:flutter_scene/scene.dart' as scene;
import 'package:vector_math/vector_math.dart' as v;

import '../stage_venue_layout.dart';
import '../../nodes/effects/wand_trail_node.dart';
import 'stage_entrance.dart';

/// Flight 和舞台共用以秒计的时间轴。轨迹按本次分配的站位计算。
class MagicianFlight {
  static const lapEnd = 5.25;
  static const hover = 6.0;
  static const release = 6.96;
  static const descent = 7.34;
  static const touchdown = 8.21;
  static const duration = 8.4;
  static const drop = 1.55;

  static const _radiusX = StageVenueLayout.stageWidth / 2 - 3.25;
  static const _radiusZ = 8.25;
  static const _centerZ = StageVenueLayout.monsterFrontZ - _radiusZ;

  final v.Vector3 feet;
  final double heading, bank, pitch;

  MagicianFlight._(this.feet, this.heading, this.bank, this.pitch);

  factory MagicianFlight.at(double time, v.Vector3 slot) {
    // 从站位对应的椭圆边缘出发，绕行一圈后沿半径收至站位。
    final start = math.atan2(slot.x / _radiusX, (slot.z - _centerZ) / _radiusZ);
    final u = (time / lapEnd).clamp(0.0, 1.0);
    // 匀速巡航，进出弯时平滑加减速。
    final phase = 2 * math.pi * u;
    final angle = start + phase - .5 * math.sin(phase) * (1 + math.cos(phase));
    final dock = entranceEase(time, lapEnd, hover);
    final descend = entranceEase(time, descent, touchdown);
    // 从吊顶两层灯环的中心穿过，降到灯架之下再向外滑入航线。
    final glide = entranceEase(time, -drop + .32, 0);
    final x = _radiusX * math.sin(angle) * glide;
    final z = -5.4 + (_centerZ + _radiusZ * math.cos(angle) + 5.4) * glide;
    final altitude =
        3.35 +
        .33 * math.sin(2 * phase) +
        4.45 * (1 - entranceEase(time, -drop, 0));
    final feet = v.Vector3(
      x + (slot.x - x) * dock,
      (altitude * (1 - dock) + 1.45 * dock) * (1 - descend),
      z + (slot.z - z) * dock,
    );
    // 由椭圆切线决定航向。收尾时取起始角，避免 atan2 在 ±π 处跳变。
    final tangent = time < lapEnd ? angle : start;
    final yaw = math.atan2(
      _radiusX * math.cos(tangent),
      -_radiusZ * math.sin(tangent),
    );
    final cruise = entranceEase(time, 0, .7) - entranceEase(time, 4.75, hover);
    return MagicianFlight._(
      feet,
      yaw * (1 - dock) * entranceEase(time, -.48, .75),
      -(.26 + .09 * math.cos(2 * phase)) * cruise,
      (.49 - .09 * math.sin(2 * phase)) * cruise,
    );
  }

  /// 绕角色腰部倾斜，底座和法阵始终留在地面。
  v.Matrix4 transform(v.Vector3 slot) => v.Matrix4.translation(feet - slot)
    ..translateByDouble(0, 1.28, 0, 1)
    ..rotateY(heading)
    ..rotateZ(bank)
    ..rotateX(pitch)
    ..translateByDouble(0, -1.28, 0, 1)
    ..rotateY(math.pi);
}

class MagicianEntrance extends StageEntrance {
  final WandTrailNode _trail;
  MagicianEntrance(scene.Node tip) : _trail = WandTrailNode(tip) {
    effects.add(_trail);
  }
  @override
  double get duration => MagicianFlight.drop + MagicianFlight.duration;
  @override
  double get arrivalTime => MagicianFlight.drop + MagicianFlight.release;

  @override
  ({String name, double time}) motion(double t) =>
      (name: 'Flight', time: t - MagicianFlight.drop);

  @override
  v.Matrix4 transform(double t, v.Vector3 slot) =>
      MagicianFlight.at(t - MagicianFlight.drop, slot).transform(slot);

  @override
  void tickEffects(double t, v.Vector3 slot) =>
      _trail.tick(t - MagicianFlight.drop);

  @override
  StageShot shot(double t, v.Vector3 slot) {
    final time = t - MagicianFlight.drop;
    final close = entranceEase(time, 4.6, 6.25);
    final aim = MagicianFlight.at(time, slot).feet + v.Vector3(0, 1.24, 0);
    final center = v.Vector3(0, 3.6, -6.45);
    aim.addScaled(
      center - aim,
      .16 * (1 - close) * entranceEase(time, -.4, .6),
    );
    // 从吊环下仰视降落，转为跟拍，挥杖时推近。
    final level = entranceEase(time, -1.24, .5);
    return (
      target: aim,
      yaw: -.21 + .24 * close,
      pitch: -.48 + .70 * level - .10 * close,
      radius: 6.8 + 3.8 * level - 5.3 * close,
    );
  }
}
