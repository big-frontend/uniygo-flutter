import 'dart:math' as math;

import 'package:flutter_scene/scene.dart' as scene;
import 'package:vector_math/vector_math.dart' as v;

import '../../nodes/effects/clay_rise_effects_node.dart';
import 'stage_entrance.dart';

/// 形成面以下的顶点已经定型，以上部分收束在不断上升的泥团里。
class ClayRise extends StageEntrance {
  final scene.Node instance;
  late final ClayRiseEffectsNode _fx;

  ClayRise(this.instance) {
    instance.visible = false;
    _fx = ClayRiseEffectsNode(instance);
    effects.add(_fx);
  }

  @override
  double get duration => 4.4;
  @override
  double get arrivalTime => 3.76;
  @override
  v.Matrix4 transform(double t, v.Vector3 slot) => v.Matrix4.rotationY(math.pi);

  static double heightAt(double t) => entranceEase(t, .55, 4.05);
  static double formed(double height, double front) =>
      entranceEase(front, height - .17, height + .06);

  @override
  void tickEffects(double t, v.Vector3 slot) => _fx.tick(t, slot);

  @override
  StageShot shot(double t, v.Vector3 slot) {
    final f = heightAt(t);
    return (
      target: slot + v.Vector3(0, .26 + .91 * f, 0),
      yaw: -.54 + .65 * f,
      pitch: .52 - .37 * f,
      radius: 4.2 + 1.42 * f,
    );
  }

  @override
  void finish() {
    instance.visible = true;
  }
}