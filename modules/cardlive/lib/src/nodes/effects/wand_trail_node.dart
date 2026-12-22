import 'dart:math' as math;

import 'package:flutter_scene/scene.dart' as scene;
import 'package:vector_math/vector_math.dart' as v;

import '../../stage/summon/magician_flight.dart';
import '../../stage/summon/stage_entrance.dart';

/// 杖尖宝石在世界空间留下的星尘，角色转身后旧粒子仍停留在原轨迹上。
final class WandTrailNode extends scene.Node {
  WandTrailNode(this.tip) : super(name: 'Wand trail') {
    final geometry = scene.SphereGeometry(radius: 1, segments: 8, rings: 6);
    scene.Mesh dot(double r, double g, double b) => scene.Mesh(
      geometry,
      scene.UnlitMaterial()..baseColorFactor = v.Vector4(r, g, b, 1),
    );
    final gold = dot(1, .74, .24),
        pink = dot(1, .24, .63),
        white = dot(1, .95, .8);
    for (var i = 0; i < 42; i++) {
      final spark = scene.Node(
        mesh: i % 3 == 0
            ? pink
            : i.isEven
            ? gold
            : white,
      );
      _stars.add(spark);
      add(spark);
    }
    for (var i = 0; i < 4; i++) {
      final length = i.isEven ? .44 : .23;
      _flare.add(
        scene.Node(
          mesh: i.isEven ? white : gold,
          localTransform: v.Matrix4.rotationZ(i * math.pi / 4)
            ..scaleByDouble(.021, length, .021, 1),
        ),
      );
    }
    add(_flare);
  }

  final scene.Node tip;
  final _stars = <scene.Node>[];
  final _path = <({double time, v.Vector3 point})>[];
  final _flare = scene.Node(name: 'Wand flash');

  void tick(double time) {
    final point = tip.globalTransform.getTranslation();
    if (_path.isNotEmpty && _path.last.time >= time) _path.removeLast();
    _path.add((time: time, point: point));
    const lifetime = .65;
    while (_path.length > 2 && _path[1].time < time - lifetime) {
      _path.removeAt(0);
    }
    final flash =
        entranceEase(time, 6.52, MagicianFlight.release) -
        entranceEase(time, MagicianFlight.release, 7.38);
    final fade = 1 - entranceEase(time, 7.24, 7.96);
    _flare.visible = flash > 0;
    _flare.localTransform = v.Matrix4.translation(point)
      ..rotateZ(time * 2)
      ..scaleByDouble(flash, flash, flash, 1);

    // 按发射时间插值，使拖尾长度不随设备帧率改变。
    var cursor = _path.length - 1;
    for (var i = 0; i < _stars.length; i++) {
      final u = i / _stars.length;
      final at = time - u * lifetime;
      final star = _stars[i];
      star.visible = at >= _path.first.time && fade > 0;
      if (!star.visible) continue;
      while (cursor > 0 && _path[cursor - 1].time >= at) {
        cursor--;
      }
      final end = _path[cursor];
      final p = end.point.clone();
      if (cursor > 0) {
        final start = _path[cursor - 1];
        p.addScaled(
          start.point - end.point,
          (end.time - at) / (end.time - start.time),
        );
      }
      final angle = i * 2.4 + time * 2;
      final spread = u * (.17 + flash * .65);
      final size =
          fade * (1 - u) * (.025 + .012 * math.cos(angle * 2) + flash * .025);
      star.localTransform = v.Matrix4.translationValues(
        p.x + spread * math.cos(angle),
        p.y + spread * math.sin(angle) - u * u * .24,
        p.z,
      )..scaleByDouble(size, size, size, 1);
    }
  }
}
