import 'dart:math' as math;

import 'package:flutter_scene/scene.dart' as s;
import 'package:vector_math/vector_math.dart' as v;

import '../../stage/summon/stage_entrance.dart';

/// 电光人的闪电枪、枪口闪光与三段锯齿电弧。
final class SparkWeaponNode extends s.Node {
  SparkWeaponNode() : super(name: 'Spark weapon') {
    _build();
  }

  static const _barrel = .58;
  static const _axis = .177;
  static const _sections = 17;

  final _gun = s.Node(name: 'Lightning gun');
  final _flash = s.Node(name: 'Plasma flash');
  final _bolts = <s.Node>[];

  static s.Material _metal(double r, double g, double b) =>
      s.PhysicallyBasedMaterial()
        ..baseColorFactor = v.Vector4(r, g, b, 1)
        ..metallicFactor = .47
        ..roughnessFactor = .32;

  void _build() {
    final gunmetal = _metal(.065, .091, .14);
    final steel = _metal(.35, .47, .54);
    final edge = _metal(.69, .77, .84);
    final black = _metal(.012, .024, .046);
    final light = s.UnlitMaterial()
      ..baseColorFactor = v.Vector4(.05, .82, 1, 1);
    final white = s.UnlitMaterial()..baseColorFactor = v.Vector4(.84, 1, 1, 1);
    void box(
      s.Material m,
      double x,
      double y,
      double z,
      double w,
      double h,
      double d, {
      double tilt = 0,
    }) {
      _gun.add(
        s.Node(
          mesh: s.Mesh(s.CuboidGeometry(v.Vector3(w, h, d)), m),
          localTransform: v.Matrix4.translationValues(x, y, z)..rotateX(tilt),
        ),
      );
    }

    void tube(s.Material m, double z, double r, double d) {
      _gun.add(
        s.Node(
          mesh: s.Mesh(
            s.CylinderGeometry(
              bottomRadius: r,
              topRadius: r,
              height: d,
              radialSegments: 12,
            ),
            m,
          ),
          localTransform: v.Matrix4.translationValues(0, _axis, z)
            ..rotateX(math.pi / 2),
        ),
      );
    }

    box(black, 0, .006, 0, .068, .207, .073, tilt: .16);
    box(steel, 0, -.096, -.016, .085, .034, .10);
    box(gunmetal, 0, .139, .106, .133, .116, .426);
    tube(black, .253, .083, .571);
    tube(steel, .264, .089, .237);
    box(gunmetal, 0, .244, .25, .119, .043, .385);
    box(edge, 0, .269, .235, .068, .012, .215);
    box(black, 0, .287, .108, .065, .044, .067);
    box(steel, 0, .274, .394, .045, .055, .029);
    for (final side in [-1.0, 1.0]) {
      box(steel, side * .071, .163, .138, .035, .119, .30);
      box(gunmetal, side * .081, .155, .135, .025, .055, .24);
      box(light, side * .095, .159, .14, .007, .012, .179);
      for (var i = 0; i < 4; i++) {
        box(
          black,
          side * .09,
          .205,
          .064 + .045 * i,
          .012,
          .032,
          .02,
          tilt: .32,
        );
      }
      box(gunmetal, side * .062, .067, .329, .052, .128, .215, tilt: -.2);
      box(edge, side * .061, .034, .411, .049, .163, .047, tilt: .52);
    }
    tube(gunmetal, .452, .12, .153);
    tube(edge, .53, .116, .033);
    tube(black, .552, .09, .027);
    tube(light, .573, .067, .017);
    tube(white, _barrel, .041, .012);
    add(_gun);
    _flash.add(
      s.Node(
        mesh: s.Mesh(
          s.SphereGeometry(radius: 1, segments: 14, rings: 8),
          white,
        ),
      ),
    );
    add(_flash);
    final cube = s.CuboidGeometry(v.Vector3.all(1));
    for (var i = 0; i < 3 * _sections; i++) {
      final n = s.Node(mesh: s.Mesh(cube, i < _sections ? white : light));
      _bolts.add(n);
      add(n);
    }
  }

  /// 返回本帧特效是否应显示；时序由 [SparkEntrance] 驱动。
  bool update(s.Node grip, double u) {
    final size = entranceEase(u, .22, 1.02) - entranceEase(u, 2.36, 2.92);
    if (size <= .001) return false;
    _gun.localTransform = grip.globalTransform.clone()
      ..rotateX(math.pi / 2)
      ..scaleByDouble(-size, size, size, 1);
    final muzzle = _gun.globalTransform.transform3(
      v.Vector3(0, _axis, _barrel),
    );
    final forward = _gun.globalTransform.rotate3(v.Vector3(0, 0, 1))
      ..normalize();
    final energy = entranceEase(u, .83, 1.55) - entranceEase(u, 1.8, 2.13);
    _flash.visible = energy > 0;
    final glow = energy * (.13 + .045 * math.sin(u * 85));
    _flash.localTransform = v.Matrix4.translation(muzzle)
      ..scaleByDouble(glow, glow, glow, 1);
    final shot = entranceEase(u, 1.5, 1.68) - entranceEase(u, 1.97, 2.14);
    final length = .46 + shot * 11;
    for (var branch = 0; branch < 3; branch++) {
      var a = muzzle;
      for (var i = 0; i < _sections; i++) {
        final part = _bolts[branch * _sections + i];
        part.visible = energy > .02;
        if (!part.visible) continue;
        final f = (i + 1) / _sections;
        final phase = (u * 25).floor() * 5.7 + i * 23.1 + branch * 11.3;
        final spread =
            (.075 + shot * .34) *
            (branch == 0 ? .51 : 1) *
            math.sin(f * math.pi);
        final b =
            muzzle +
            forward * (length * f) +
            v.Vector3(math.sin(phase), math.cos(phase * .72), 0) * spread;
        final d = b - a;
        final w = energy * (branch == 0 ? .049 : .021) * (1 - .6 * f);
        part.localTransform = v.Matrix4.compose(
          (a + b) * .5,
          v.Quaternion.fromTwoVectors(v.Vector3(0, 0, 1), d.normalized()),
          v.Vector3(w, w, d.length + .015),
        );
        a = b;
      }
    }
    return true;
  }
}
