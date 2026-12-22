import 'dart:math' as math;
import 'package:flutter_scene/scene.dart' as scene;
import 'package:vector_math/vector_math.dart' as vm;

import 'stage_entrance.dart';
import '../../nodes/effects/breach_effects_node.dart';
import '../../stage/stage_venue_layout.dart';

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
  BreachEffectsNode? _fx;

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
    var fx = _fx;
    if (fx == null) {
      fx = BreachEffectsNode(
        origin: _wall,
        yaw: _normalYaw,
        mouth: _mouth,
        upper: _upper,
      );
      _fx = fx;
      effects.add(fx);
    }
    fx.tick(t);
  }
}
