import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_scene/scene.dart' as scene;
import 'package:vector_math/vector_math.dart' as vm;

import 'stage_entrance.dart';
import 'stage_venue_layout.dart';

const _tau = 2 * math.pi;
const _launch = 4.6;
const _lapEnd = 8.72;

vm.Vector3 _mix(vm.Vector3 a, vm.Vector3 b, double u) => a + (b - a) * u;

double _turn(double a, double b, double u) =>
    a + math.atan2(math.sin(b - a), math.cos(b - a)) * u;

/// 翻转导入的 GLB 后，龙头仍偏向 +X。让头先于肩和翼尖穿过墙面。
class DragonBreach extends StageEntrance {
  DragonBreach(scene.Node instance, {required this.slifer})
    : _mouth = instance.getChildByName('Mouth')!,
      _upper = slifer ? instance.getChildByName('UpperMouth')! : null;

  final bool slifer;
  final scene.Node _mouth;
  final scene.Node? _upper;
  _BreachEffects? _fx;

  @override
  double get duration => slifer ? 11 : 8;
  @override
  double get arrivalTime => duration - .16;
  @override
  double get roarTime => 1.25;
  @override
  List<(double, EntranceSound)> get sounds => slifer
      ? const [
          (.74, EntranceSound.breach),
          (3.85, EntranceSound.thunder),
          (4.15, EntranceSound.thunder),
        ]
      : const [(.74, EntranceSound.breach), (3.85, EntranceSound.blast)];
  @override
  ({String name, double time}) motion(double t) => (name: 'Breach', time: t);

  // ConcertVenue 左侧吸音板、后屏中央标志的内表面。
  vm.Vector3 get _wall => slifer
      ? vm.Vector3(21.23, 4.25, -7.4)
      : vm.Vector3(0, 3.45, StageVenueLayout.backWallZ + .46);
  double get _normalYaw => slifer ? -math.pi / 2 : 0;
  vm.Vector3 get _inward => slifer ? vm.Vector3(-1, 0, 0) : vm.Vector3(0, 0, 1);

  // 一整圈，进出弯各用 12% 时间加减速，其余路段匀速。
  double _phase(double t) {
    final u = ((t - _launch) / (_lapEnd - _launch)).clamp(0.0, 1.0);
    const edge = .12;
    final distance = u < edge
        ? u * u / (2 * edge)
        : u > 1 - edge
        ? 1 - edge - (1 - u) * (1 - u) / (2 * edge)
        : u - edge / 2;
    return distance * _tau / (1 - edge);
  }

  vm.Vector3 _feet(double t, vm.Vector3 slot) {
    // 天空龙先伸颈，双口射击完成后肩翼才跟着穿出墙面。
    final push = slifer
        ? .90 * entranceEase(t, .48, 1.59) + .10 * entranceEase(t, 4.35, 4.6)
        : entranceEase(t, .48, 1.59);
    final exit = _wall + _inward * (-1.6 + (slifer ? 1.86 : 2.02) * push);
    exit.y -= slifer ? 1.24 : 1.45;
    if (t <= _launch) return exit;
    final land = entranceEase(t, duration - .9, duration - .05);
    final cruise = entranceEase(t, _launch, _launch + .86);
    if (slifer) {
      final angle = _phase(t);
      final orbit = vm.Vector3(
        (exit.x + (14.4 - exit.x) * cruise) * math.cos(angle),
        exit.y + cruise * (.56 - .31 * math.sin(angle * 2)),
        exit.z + 1.4 * cruise - 10.65 * math.sin(angle),
      );
      final approach = slot + vm.Vector3(0, 3.32, 0);
      final dock = entranceEase(t, _lapEnd, duration - .9);
      return _mix(_mix(orbit, approach, dock), slot, land);
    }
    final u = entranceEase(t, _launch, duration - .9);
    final bend = vm.Vector3(slot.x * .42 + 2, 3.42, -13.5);
    final approach = slot + vm.Vector3(0, 3.24, 0);
    final arc = _mix(_mix(exit, bend, u), _mix(bend, approach, u), u);
    arc.y = exit.y + (3.24 - exit.y) * cruise + .33 * math.sin(math.pi * u);
    return _mix(arc, slot, land);
  }

  @override
  vm.Matrix4 transform(double t, vm.Vector3 slot) {
    if (t >= duration - .05) return vm.Matrix4.rotationY(math.pi);
    final feet = _feet(t, slot);
    final start = entranceEase(t, _launch, _launch + .88);
    final brake = entranceEase(t, duration - 1.37, duration - .54);
    final flight = start - brake;
    final angle = _phase(t);
    var heading = _normalYaw - .45;
    if (slifer) {
      // 椭圆切线决定飞行朝向，回到左侧再转向本次分配的召唤区。
      final tangent = math.atan2(
        -14.4 * math.sin(angle),
        -10.65 * math.cos(angle),
      );
      final approach = math.atan2(slot.x - 14.4, slot.z - (_wall.z + 1.4));
      heading = _turn(heading, tangent, start);
      heading = _turn(
        heading,
        approach,
        entranceEase(t, _lapEnd - .35, _lapEnd + .43),
      );
    } else {
      heading = _turn(heading, math.atan2(slot.x, slot.z - _wall.z), start);
    }
    final scale = 1 + (slifer ? .28 : .14) * flight;
    final bank = slifer
        ? .32 * (start - entranceEase(t, _lapEnd - .5, _lapEnd + .25))
        : -.18 * flight;
    return vm.Matrix4.translation(feet - slot)
      ..translateByDouble(0, 1.23, 0, 1)
      ..rotateY(_turn(heading, 0, brake))
      ..rotateZ(bank)
      ..rotateX(.32 * flight)
      ..scaleByDouble(scale, scale, scale, 1)
      ..translateByDouble(0, -1.23, 0, 1)
      ..rotateY(math.pi);
  }

  @override
  StageShot shot(double t, vm.Vector3 slot) {
    final roar = entranceEase(t, .96, 1.93) - entranceEase(t, 3.06, 3.86);
    final fire = entranceEase(t, 3.24, 4.35) - entranceEase(t, 4.35, 5.42);
    final fly = entranceEase(t, 4.61, 5.55);
    final close = entranceEase(t, duration - 1.6, duration - .48);
    final aim = _normalYaw + (slifer ? .332 : .43);
    final target = _mix(
      _wall,
      _feet(t, slot) + vm.Vector3(0, 1.3, 0),
      entranceEase(t, .72, 1.65),
    );
    target.addScaled(_inward, .66 * roar);
    target.addScaled(vm.Vector3(math.sin(aim), 0, math.cos(aim)), fire * 1.9);
    final shake = entranceEase(t, .73, .8) - entranceEase(t, .8, 1.23);
    target.y += .065 * math.sin(t * 70) * shake + .18 * roar;
    target.x += .056 * math.cos(t * 83) * shake;
    var yaw = slifer ? -.71 + .29 * fire : -.38 - .22 * fire;
    if (slifer) {
      // 绕场时从内圈跟拍，镜头始终在实体墙和吊顶以内。
      yaw = _turn(yaw, _phase(t) - math.pi / 2, fly);
      yaw = _turn(yaw, -.32, entranceEase(t, _lapEnd - .27, _lapEnd + 1.12));
    }
    return (
      target: target,
      yaw: math.atan2(math.sin(yaw), math.cos(yaw)),
      pitch: .045 - .10 * roar + .055 * fly,
      radius: 6.8 - 3.24 * roar + 1.28 * fire + 2.1 * fly - 3.35 * close,
    );
  }

  @override
  void tickEffects(double t, vm.Vector3 slot) {
    final fx = _fx ??= _BreachEffects(
      effects,
      _wall,
      _normalYaw,
      _mouth,
      _upper,
    );
    fx.tick(t);
  }
}

scene.UnlitMaterial _color(double r, double g, double b, [double alpha = 1]) =>
    scene.UnlitMaterial()
      ..baseColorFactor = vm.Vector4(r, g, b, alpha)
      ..alphaMode = alpha == 1 ? scene.AlphaMode.opaque : scene.AlphaMode.blend;

class _BreachEffects {
  final _opening = scene.Node(name: 'Fractured wall');
  final _debris = <scene.Node>[];
  final _shots = <_Bolt>[];

  _BreachEffects(
    scene.Node root,
    vm.Vector3 origin,
    double yaw,
    scene.Node mouth,
    scene.Node? upper,
  ) {
    final slifer = upper != null;
    final wall = scene.Node(
      name: 'Breach plane',
      localTransform: vm.Matrix4.translation(origin)..rotateY(yaw),
    );
    root.add(wall);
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
    if (slifer) _shots.add(_Bolt(root, upper, 3.85, tint, true));
    _shots.add(_Bolt(root, mouth, slifer ? 4.15 : 3.85, tint, slifer));
  }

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

/// 弹体蓄力时跟着牙齿移动，离口后锁定各自的发射点和弹道。
class _Bolt {
  final scene.Node mouth;
  final double release;
  final bool lightning;
  final _core = scene.Node(name: 'Charge');
  final _wake = scene.Node(name: 'Plasma wake');
  final _wave = scene.Node(name: 'Pressure wave');
  vm.Vector3? _origin, _axis;

  _Bolt(
    scene.Node root,
    this.mouth,
    this.release,
    vm.Vector3 tint,
    this.lightning,
  ) {
    root.add(_core);
    root.add(_wake);
    root.add(_wave);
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
