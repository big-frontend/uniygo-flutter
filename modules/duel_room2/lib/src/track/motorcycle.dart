import 'dart:math' as math;

import 'package:flame_3d/components.dart';
import 'package:flame_3d/game.dart';
import 'package:flame_3d/resources.dart';

import 'mesh_builder.dart';

const _carbon = 0x20233b;
const _steel = 0x8294b5;
const _rubber = 0x131528;
const _radius = .355;

class Motorcycle extends Component3D {
  Motorcycle({required this.rival, required Mesh wheel}) {
    add(MeshComponent(mesh: _riderAndBike(rival)));
    for (final z in [-.83, .83]) {
      final part = MeshComponent(mesh: wheel, position: Vector3(0, _radius, z));
      _wheels.add(part);
      add(part);
    }
  }
  final bool rival;
  final _wheels = <MeshComponent>[];

  void roll(double meters) {
    for (final part in _wheels) {
      part.rotation.setEuler(0, -meters / _radius, 0);
    }
  }

  static Mesh buildWheel() {
    final m = MeshBuilder();
    Vector3 axle(double x) => Vector3(x, 0, 0);
    m.tube(axle(-.115), axle(.115), _radius, _radius, 0x25283a, sides: 32);
    for (final side in [-1.0, 1.0]) {
      m.tube(
        axle(.115 * side),
        axle(.139 * side),
        _radius,
        .294,
        _rubber,
        sides: 32,
      );
      m.tube(
        axle(.139 * side),
        axle(.143 * side),
        .25,
        .25,
        0x57edff,
        sides: 32,
      );
      m.tube(
        axle(.143 * side),
        axle(.15 * side),
        .224,
        .224,
        _carbon,
        sides: 28,
      );
      for (int i = 0; i < 6; i++) {
        final a = i * math.pi / 3;
        m.tube(
          axle(side * .15),
          Vector3(side * .15, .22 * math.cos(a), .22 * math.sin(a)),
          .035,
          .014,
          _steel,
          sides: 5,
        );
      }
    }
    m.tube(axle(-.183), axle(.183), .096, .096, 0x4d5874, sides: 12);
    return m.build();
  }
}

Mesh _riderAndBike(bool rival) {
  final m = MeshBuilder();
  final body = rival ? 0xe1eeff : 0xee2038;
  final panel = rival ? 0x788ca8 : 0xb50c27;
  final accent = rival ? 0xffb744 : 0x41eeff;
  final trim = rival ? 0xffb43e : 0xffefce;
  // The model faces -Z. Split the tank, belly pan, seat and upswept tail.
  m.hull([
    (-1.22, .74, 0, 0),
    (-.83, .85, .43, .31),
    (-.45, .69, .46, .44),
    (.14, .65, .31, .39),
    (.62, .67, 0, 0),
  ], body);
  m.hull([
    (-.68, .44, 0, 0),
    (-.34, .40, .39, .25),
    (.28, .47, .32, .22),
    (.69, .58, 0, 0),
  ], _carbon);
  m.hull([
    (-.14, .83, 0, 0),
    (.25, .84, .31, .17),
    (.67, .91, .26, .13),
    (.85, .97, 0, 0),
  ], _rubber);
  m.hull([
    (.27, .79, 0, 0),
    (.56, .88, .36, .19),
    (.98, 1.02, .31, .12),
    (1.16, 1.04, .19, .06),
    (1.17, 1.04, 0, 0),
  ], body);
  m.hull([
    (-1.13, .93, 0, 0),
    (-.91, 1.1, .26, .11),
    (-.63, 1.2, 0, 0),
  ], 0x284968);
  m.box(0, 1.045, 1.17, .35, .056, .024, 0xff511b);
  m.box(0, 1.047, 1.185, .26, .024, .008, 0xffed94);
  // Pitched forward racing posture. Layered armour, boots, elbows and gloves.
  m.hull(
    [
      (.5, .94, 0, 0),
      (.22, 1.02, .265, .19),
      (-.16, 1.22, .31, .22),
      (-.42, 1.31, .345, .20),
      (-.55, 1.30, 0, 0),
    ],
    _carbon,
    sides: 14,
  );
  m.hull([
    (.18, 1.15, 0, 0),
    (-.12, 1.36, .244, .11),
    (-.39, 1.435, .292, .115),
    (-.52, 1.44, 0, 0),
  ], body);
  m.tube(Vector3(0, 1.32, -.41), Vector3(0, 1.54, -.60), .15, .14, _rubber);
  m.hull(
    [
      (-.93, 1.54, 0, 0),
      (-.8, 1.57, .196, .212),
      (-.63, 1.59, .228, .242),
      (-.49, 1.59, .196, .21),
      (-.408, 1.59, .117, .115),
      (-.38, 1.59, 0, 0),
    ],
    body,
    sides: 18,
  );
  m.hull([
    (-.97, 1.56, 0, 0),
    (-.82, 1.6, .205, .121),
    (-.71, 1.6, .236, .096),
    (-.575, 1.59, 0, 0),
  ], 0x10273b);
  m.box(0, 1.591, -.395, .195, .037, .022, accent);
  for (final s in [-1.0, 1.0]) {
    Vector3 p(double x, double y, double z) => Vector3(x * s, y, z);
    m.tube(p(.16, .36, .83), p(.23, .45, -.14), .061, .075, _steel);
    m.tube(p(.16, .36, -.83), p(.21, 1.02, -.58), .054, .057, 0xe9ad51);
    m.tube(p(.27, .85, -.7), p(.52, 1.13, -.69), .026, .029, _carbon);
    m.hull(
      [(-.82, 1.15, 0, 0), (-.74, 1.15, .114, .066), (-.69, 1.15, 0, 0)],
      panel,
      x: s * .52,
    );
    m.tube(p(.16, .98, .24), p(.377, .59, -.24), .139, .132, _carbon);
    m.tube(p(.377, .59, -.24), p(.33, .355, .24), .122, .086, panel);
    m.tube(p(.33, .355, .26), p(.33, .31, -.06), .098, .082, _carbon);
    m.tube(p(.26, 1.33, -.37), p(.435, 1.04, -.25), .138, .098, body);
    m.tube(p(.435, 1.04, -.25), p(.36, 1.01, -.67), .104, .076, _rubber);
    m.tube(p(.435, 1.04, -.28), p(.43, 1.035, -.36), .108, .103, trim);
    m.tube(p(.36, 1.01, -.67), p(.30, 1.01, -.75), .086, .07, _carbon);
    m.tube(p(.24, 1.42, -.34), p(.08, 1.28, .053), .025, .017, trim);
    m.tube(p(.09, 1.807, -.69), p(.066, 1.69, -.437), .017, .016, trim);
    // Contrasting suit and helmet flashes on the rear-facing surfaces.
    m.tube(p(.25, 1.402, -.14), p(.055, 1.28, .13), .023, .021, trim, sides: 6);
    m.tube(
      p(.185, 1.305, -.03),
      p(.055, 1.206, .195),
      .021,
      .015,
      accent,
      sides: 6,
    );
    m.tube(
      p(.17, 1.715, -.524),
      p(.062, 1.65, -.39),
      .016,
      .011,
      trim,
      sides: 6,
    );
    m.tube(
      p(.202, 1.642, -.492),
      p(.066, 1.59, -.369),
      .017,
      .018,
      _carbon,
      sides: 6,
    );
    m.tube(p(.32, .93, .65), p(.22, .947, 1.14), .028, .012, trim, sides: 6);
    // Side blades, triple vents, twin exhaust nozzles.
    m.hull(
      [
        (-1, .78, 0, 0),
        (-.56, .76, .157, .234),
        (-.19, .72, .136, .216),
        (.36, .54, 0, 0),
      ],
      body,
      x: s * .353,
    );
    for (var i = 0; i < 3; i++) {
      m.tube(
        p(.49, .77, -.51 + i * .072),
        p(.47, .64, -.41 + i * .072),
        .015,
        .011,
        _carbon,
      );
    }
    m.hull(
      [
        (.15, .66, 0, 0),
        (.56, .785, .123, .166),
        (.93, .891, .095, .10),
        (1.16, .982, 0, 0),
      ],
      panel,
      x: s * .31,
    );
    m.tube(
      p(.242, .50, .32),
      p(.32, .738, .968),
      .083,
      .125,
      _carbon,
      sides: 12,
    );
    m.tube(
      p(.32, .738, .968),
      p(.323, .75, 1.015),
      .126,
      .116,
      _steel,
      sides: 12,
    );
    m.tube(
      p(.323, .75, 1.015),
      p(.323, .756, 1.046),
      .102,
      .101,
      accent,
      sides: 12,
    );
    m.tube(p(.323, .756, 1.046), p(.323, .759, 1.052), .061, .065, 0xe3ffff);
    m.tube(p(.26, 1.044, .95), p(.173, 1.045, 1.18), .029, .015, trim);
  }
  return m.build();
}
