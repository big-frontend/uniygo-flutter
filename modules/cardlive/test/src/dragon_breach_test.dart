import 'dart:math' as math;

import 'package:cardlive/src/stage/summon/dragon_breach.dart';
import 'package:cardlive/src/stage/stage_camera_geometry.dart';
import 'package:cardlive/src/stage/stage_venue_layout.dart';
import 'package:flutter_scene/scene.dart' as scene;
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart' as vm;

DragonBreach _dragon(bool slifer) {
  final instance = scene.Node()..add(scene.Node(name: 'Mouth'));
  if (slifer) instance.add(scene.Node(name: 'UpperMouth'));
  return DragonBreach(instance, slifer: slifer);
}

void main() {
  test('天空龙从画面左侧墙面穿出，白龙从后方屏幕穿出', () {
    final slot = StageVenueLayout.slotPosition(0);
    final red = _dragon(true), blue = _dragon(false);
    vm.Vector3 position(DragonBreach dragon, double t) =>
        slot + dragon.transform(t, slot).getTranslation();
    expect(position(red, 0).x, greaterThan(22));
    expect(position(red, 1.6).x, inInclusiveRange(20, 21.2));
    expect(position(blue, 0).z, lessThan(StageVenueLayout.backWallZ));
    expect(position(blue, 1.6).z, greaterThan(StageVenueLayout.backWallZ));
    for (final dragon in [red, blue]) {
      expect(dragon.motion(3.85), (name: 'Breach', time: 3.85));
      expect(dragon.roarTime, 1.25);
      expect(
        position(dragon, 3.85).distanceTo(position(dragon, 1.6)),
        lessThan(.001),
      );
      expect(
        dragon.shot(2.1, slot).radius,
        lessThan(dragon.shot(4.1, slot).radius),
      );
    }
  });

  test('天空龙完整绕场一圈，机位处于吊顶下方，轨迹避开背景屏', () {
    final dragon = _dragon(true);
    final slot = StageVenueLayout.slotPosition(0);
    final center = vm.Vector3(0, 0, -6);
    var sweep = 0.0;
    double? previous;
    for (var i = 0; i <= 412; i++) {
      final t = 4.6 + i / 100;
      final pivot = dragon
          .transform(t, slot)
          .transform3(vm.Vector3(0, 1.23, 0));
      final radial = pivot + slot - center;
      final angle = math.atan2(-radial.z, radial.x);
      if (previous != null) {
        final delta = angle - previous;
        sweep += math.atan2(math.sin(delta), math.cos(delta));
      }
      previous = angle;
      expect(radial.x * radial.x + radial.z * radial.z, greaterThan(100));
      expect(radial.y, inInclusiveRange(4, 5.3));
      expect(radial.z + center.z, greaterThan(-17));
      final shot = dragon.shot(t, slot);
      for (final aspect in [.6, 1.0]) {
        final camera =
            shot.target +
            stageOrbitOffset(shot.yaw, shot.pitch, shot.radius / aspect);
        expect(camera.y, lessThan(7.8));
        expect(camera.x.abs(), lessThan(21.3));
        expect(camera.z, inInclusiveRange(-18.9, 15));
      }
    }
    expect(sweep, closeTo(2 * math.pi, .08));
  });

  test('任意站位均平滑落地并恢复舞台标准朝向', () {
    for (final slifer in [false, true]) {
      final dragon = _dragon(slifer);
      expect(dragon.duration, slifer ? 11 : 8);
      for (var i = 0; i < StageVenueLayout.capacity; i++) {
        final slot = StageVenueLayout.slotPosition(i);
        final end = dragon.transform(dragon.duration, slot);
        expect(end, vm.Matrix4.rotationY(math.pi));
        final arrive = dragon
            .transform(dragon.arrivalTime, slot)
            .getTranslation();
        expect(arrive.length, lessThan(.17));
        var previous = dragon
            .transform(4.6, slot)
            .transform3(vm.Vector3(0, 1, -1));
        for (var frame = 461; frame <= dragon.duration * 100; frame++) {
          final point = dragon
              .transform(frame / 100, slot)
              .transform3(vm.Vector3(0, 1, -1));
          expect(
            point.distanceTo(previous),
            lessThan(.35),
            reason: 'slot=$i frame=$frame',
          );
          previous = point;
        }
      }
    }
  });
}
