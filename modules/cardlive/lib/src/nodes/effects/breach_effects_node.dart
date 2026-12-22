import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_scene/scene.dart' as scene;
import 'package:vector_math/vector_math.dart' as vm;

import '../../stage/summon/stage_entrance.dart';

const _tau = 2 * math.pi;

scene.UnlitMaterial _color(double r, double g, double b, [double alpha = 1]) =>
    scene.UnlitMaterial()
      ..baseColorFactor = vm.Vector4(r, g, b, alpha)
      ..alphaMode = alpha == 1 ? scene.AlphaMode.opaque : scene.AlphaMode.blend;

/// 穿墙演出特效根节点：碎裂墙面、飞散碎片与龙息弹体。
final class BreachEffectsNode extends scene.Node {
  BreachEffectsNode({
    required vm.Vector3 origin,
    required double yaw,
    required scene.Node mouth,
    required scene.Node? upper,
  }) : super(name: 'Breach effects') {
    final slifer = upper != null;
    final wall = scene.Node(
      name: 'Breach plane',
      localTransform: vm.Matrix4.translation(origin)..rotateY(yaw),
    );
    add(wall);
    wall.add(_opening);
    final tint = slifer ? vm.Vector3(1, .36, .025) : vm.Vector3(.05, .61, 1);
    _opening.add(scene.Node(mesh: _fracture(tint)));
    final shard = scene.WedgeGeometry(vm.Vector3.all(1));
    final pieces = [
      scene.Mesh(shard, _color(.05, .09, .15)),
      scene.Mesh(shard, _color(.18, .24, .30)),
      scene.Mesh(shard, _color(tint.x, tint.y, tint.z)),
    ];
    for (var i = 0; i < 36; i++) {
      final chip = scene.Node(mesh: pieces[i % 5 == 0 ? 2 : i % 2]);
      wall.add(chip);
      _debris.add(chip);
    }
    if (slifer) {
      final bolt = BreachBoltNode(
        mouth: upper,
        release: 3.85,
        tint: tint,
        lightning: true,
      );
      add(bolt);
      _shots.add(bolt);
    }
    final bolt = BreachBoltNode(
      mouth: mouth,
      release: slifer ? 4.15 : 3.85,
      tint: tint,
      lightning: slifer,
    );
    add(bolt);
    _shots.add(bolt);
  }

  final _opening = scene.Node(name: 'Fractured wall');
  final _debris = <scene.Node>[];
  final _shots = <BreachBoltNode>[];

  // 同一张网格绘制深色内壁、锯齿断面、亮边和向外分叉的墙面裂纹。
  scene.Mesh _fracture(vm.Vector3 tint) {
    final xyz = <double>[];
    final colors = <double>[];
    void triangle(vm.Vector3 a, vm.Vector3 b, vm.Vector3 c, vm.Vector3 rgb) {
      for (final p in [a, b, c]) {
        xyz.addAll(p.storage);
        colors.addAll([rgb.x, rgb.y, rgb.z, 1]);
      }
    }

    final random = math.Random(863);
    final rim = List.generate(38, (i) {
      final angle = i * _tau / 38;
      final r = 1.4 + random.nextDouble() * .37;
      return vm.Vector3(math.cos(angle) * r, math.sin(angle) * r * .92, .02);
    });
    for (var i = 0; i < rim.length; i++) {
      final a = rim[i], b = rim[(i + 1) % rim.length];
      final edge = a * 1.1, next = b * 1.1;
      edge.z = .12 * random.nextDouble();
      final stone = vm.Vector3(.09, .14, .20) * (.45 + random.nextDouble());
      triangle(vm.Vector3.zero(), b, a, vm.Vector3(.001, .002, .006));
      triangle(a, b, edge, stone);
      triangle(b, next, edge, stone * .6);
      triangle(edge, next, edge * 1.04, tint);
      if (i % 3 == 0) {
        final kink = a * 1.19 + b * .12;
        final tip = a * (1.46 + random.nextDouble() * .3);
        final root = a * 1.09;
        triangle(root, kink, root + (b - a) * .16, tint);
        triangle(kink, tip, kink + (b - a) * .085, tint);
      }
    }
    return scene.Mesh(
      scene.MeshGeometry.fromArrays(
        positions: Float32List.fromList(xyz),
        colors: Float32List.fromList(colors),
      ),
      _color(1, 1, 1)..doubleSided = true,
    );
  }

  void tick(double t) {
    final open = entranceEase(t, .48, .98) - entranceEase(t, 5.25, 6.02);
    _opening.visible = open > 0;
    if (_opening.visible) {
      _opening.localTransform = vm.Matrix4.diagonal3Values(open, open, 1);
    }
    for (var i = 0; i < _debris.length; i++) {
      final piece = _debris[i];
      final age = t - .7 - .022 * (i % 7);
      final angle = 2.4 * i;
      final r = .43 + (1.1 + (i % 6) * .64) * age;
      final y = math.sin(angle) * r + 1.55 * age - 4.9 * age * age;
      piece.visible = age > 0 && age < 1.38 && y > -3.42;
      if (!piece.visible) continue;
      final size = (.07 + .043 * (i % 5)) * (1 - entranceEase(age, .68, 1.38));
      piece.localTransform =
          vm.Matrix4.translationValues(
              r * math.cos(angle),
              y,
              age * (1.4 + 3 * math.sin(i * 1.63).abs()),
            )
            ..rotateX(angle + age * 6)
            ..rotateY(i - age * 11)
            ..scaleByDouble(size, size * 1.62, size * .53, 1);
    }
    for (final bolt in _shots) {
      bolt.tick(t);
    }
  }
}

/// 龙息/召雷弹：蓄力时跟随嘴部，离口后锁定各自发射点与弹道。
final class BreachBoltNode extends scene.Node {
  BreachBoltNode({
    required this.mouth,
    required this.release,
    required vm.Vector3 tint,
    required this.lightning,
  }) : super(name: 'Breach bolt') {
    add(_core);
    add(_wake);
    add(_wave);
    final sphere = scene.SphereGeometry(radius: 1, segments: 16, rings: 10);
    final white = _color(1, .99, .90);
    final energy = _color(tint.x, tint.y, tint.z);
    final haze = _color(tint.x, tint.y, tint.z, .28);
    _core.add(scene.Node(mesh: scene.Mesh(sphere, white)));
    for (final s in [1.23, 1.58, 2.15]) {
      _core.add(
        scene.Node(
          mesh: scene.Mesh(sphere, haze),
          localTransform: vm.Matrix4.diagonal3Values(s, s, s),
        ),
      );
    }
    final ring = scene.TorusGeometry(
      radius: 1,
      tubeRadius: .032,
      radialSegments: 36,
      tubularSegments: 5,
    );
    for (var i = 0; i < 3; i++) {
      _core.add(
        scene.Node(
          mesh: scene.Mesh(ring, energy),
          localTransform: vm.Matrix4.rotationZ(i * _tau / 3)
            ..rotateX(.44)
            ..scaleByDouble(1.75, 1, 1.75, 1),
        ),
      );
    }
    _wave.add(
      scene.Node(
        mesh: scene.Mesh(ring, haze),
        localTransform: vm.Matrix4.rotationX(math.pi / 2),
      ),
    );
    final cone = scene.CylinderGeometry(
      bottomRadius: .01,
      topRadius: 1,
      height: 1,
      radialSegments: 16,
    );
    for (final s in [1.44, .82, .42]) {
      _wake.add(
        scene.Node(
          mesh: scene.Mesh(
            cone,
            s > 1
                ? haze
                : s < .5
                ? white
                : energy,
          ),
          localTransform: vm.Matrix4.translationValues(0, 0, -.5)
            ..rotateX(math.pi / 2)
            ..scaleByDouble(s, 1, s, 1),
        ),
      );
    }
    // 召雷弹外沿是折线闪电，疾风弹是螺旋气流。每条轨迹共用一个绘制批次。
    final arcs = <double>[];
    for (var j = 0; j < 3; j++) {
      for (var k = 0; k < 18; k++) {
        for (final i in [k, k + 1]) {
          final u = i / 18;
          final angle = j * _tau / 3 + u * _tau * (lightning ? .53 : 1.4);
          final radius =
              (1.64 - u) * (lightning ? 1 + .4 * math.sin(i * 9.7 + j) : 1);
          arcs.addAll([radius * math.cos(angle), radius * math.sin(angle), -u]);
        }
      }
    }
    _wake.add(
      scene.Node(
        mesh: scene.Mesh(
          scene.LineSegmentsGeometry(
            scene.LineSegmentData(positions: Float32List.fromList(arcs)),
            width: .022,
          ),
          lightning ? white : energy,
        ),
      ),
    );
  }

  final scene.Node mouth;
  final double release;
  final bool lightning;
  final _core = scene.Node(name: 'Charge');
  final _wake = scene.Node(name: 'Plasma wake');
  final _wave = scene.Node(name: 'Pressure wave');
  vm.Vector3? _origin, _axis;

  void tick(double t) {
    final age = t - release;
    _core.visible = age > -.47 && age < .75;
    _wake.visible = age > 0 && age < .75;
    _wave.visible = age > 0 && age < .43;
    if (!_core.visible) return;
    final mount = mouth.globalTransform;
    final origin = _origin ?? mount.getTranslation();
    final axis = _axis ?? mount.rotate3(vm.Vector3(0, 0, 1)).normalized();
    if (age >= 0) {
      _origin = origin;
      _axis = axis;
    }
    final radius =
        (lightning ? .076 : .155) *
        entranceEase(age, -.47, -.03) *
        (1 + (lightning ? 2.1 : 1.52) * entranceEase(age, 0, .19)) *
        (1 - entranceEase(age, .57, .75));
    final distance = math.max(0.0, age) * (lightning ? 21 : 24);
    final point = origin + axis * distance;
    final heading = vm.Quaternion.fromTwoVectors(vm.Vector3(0, 0, 1), axis);
    _core.localTransform = vm.Matrix4.compose(
      point,
      heading,
      vm.Vector3.all(radius),
    )..rotateZ(age * 14);
    if (_wake.visible) {
      _wake.localTransform = vm.Matrix4.compose(
        point,
        heading,
        vm.Vector3(radius, radius, math.min(distance, 4.2)),
      )..rotateZ(age * 21);
    }
    if (_wave.visible) {
      final pulse = 1 - entranceEase(age, .07, .43);
      _wave.localTransform = vm.Matrix4.compose(
        origin + axis * (age * 2),
        heading,
        vm.Vector3(.21 + age * 2, .21 + age * 2, pulse),
      );
    }
  }
}
