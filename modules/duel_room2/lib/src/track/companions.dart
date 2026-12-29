import 'dart:math' as m;
import 'package:flame_3d/components.dart';
import 'package:flame_3d/game.dart';
import 'mesh_builder.dart';

const dark = 0x17263e,
    pearl = 0xe0efff,
    silver = 0x879fc8,
    gold = 0xffb245,
    aqua = 0x24ffec,
    cyan = 0x00cbbc;
final v = Vector3.new;

class Beast extends Component3D {
  Beast(this.enemy) {
    add(MeshComponent(mesh: (enemy ? knight() : dragon()).build()));
    for (final s in [-1.0, 1.0]) {
      final wing = MeshComponent(mesh: plumes(s, enemy).build());
      wings.add(wing);
      add(wing);
    }
  }
  final bool enemy;
  final wings = <MeshComponent>[];
  void flap(double t, double charge) {
    for (int i = 0; i < 2; i++) {
      final s = i == 0 ? -1.0 : 1.0;
      final a = t * (enemy ? 4 : 4.6) + (enemy ? 2 : 0);
      wings[i].rotation.setEuler(
        0,
        .05 * m.sin(a + .4),
        s * (.08 + .23 * m.sin(a) + charge * .27),
      );
    }
  }
}

void blade(
  MeshBuilder g,
  Vector3 a,
  Vector3 b,
  Vector3 wide,
  Vector3 axis,
  int light,
  int low, {
  double bias = .39,
}) {
  final c = a + (b - a) * bias;
  final ring = [c + wide, c + axis, c - wide, c - axis];
  for (int i = 0; i < 4; i++) {
    final x = ring[i], y = ring[(i + 1) % 4];
    final col = [light, low, shade(low, .72), shade(light, .80)][i];
    g.face(a, x, y, a, col);
    g.face(x, b, b, y, shade(col, 1.16));
  }
}

MeshBuilder plumes(double s, bool foe) {
  final g = MeshBuilder();
  final hi = foe ? 0xff5a2a : pearl,
      lo = foe ? 0xb31f32 : silver,
      energy = foe ? 0xffac36 : aqua;
  final p = v(.22 * s, foe ? .68 : .16, foe ? .28 : -.23);
  final j = v(1.05 * s, 1.12, .45);
  final tip = v(1.88 * s, 1.69, 1.90);
  g.tube(p, j, .19, .12, dark, sides: 7);
  g.tube(j, tip, .12, .01, gold, sides: 7);
  for (int i = 0; i < 8; i++) {
    final f = i / 7;
    final root = p + (j - p) * (.13 + .86 * f);
    final end = v(
      (.42 + 1.88 * f) * s,
      (-.24 + 1.97 * f),
      1.78 + 1.24 * f + .2 * m.sin(f * 3),
    );
    final wide = v(-.11 * s, .18, -.04);
    final side = v(.095 * s, .03, 0);
    blade(g, root, end, wide * 1.22, side, foe ? 0xd72b27 : 0x02798c, dark);
    blade(
      g,
      root + side * .93,
      end + side * .1,
      wide * .83,
      side * .48,
      energy,
      foe ? 0xf1411e : cyan,
    );
    blade(
      g,
      root - side * .93,
      end - side * .1,
      wide * .83,
      side * .48,
      energy,
      foe ? 0xf1411e : cyan,
    );
    blade(g, root, root + (end - root) * .63, wide * 1.12, side * 1.68, hi, lo);
    if (i.isEven) g.tube(root + wide * .65, end, .021, 0, 0xfff6ba, sides: 4);
  }
  blade(
    g,
    p,
    j + (j - p) * .2,
    v(-.13 * s, .12, -.22),
    v(.23 * s, 0, 0),
    hi,
    lo,
  );
  blade(
    g,
    j,
    tip + v(.02 * s, .19, .5),
    v(-.12 * s, .13, -.04),
    v(.13 * s, .04, 0),
    hi,
    lo,
  );
  g.tube(p + v(0, .1, -.15), j + v(0, .12, -.14), .047, .018, gold);
  return g;
}

MeshBuilder dragon() {
  final g = MeshBuilder();
  g.hull([
    (-1, .14, 0, 0),
    (-.55, .07, .43, .52),
    (-.15, .03, .56, .53),
    (.48, -.07, .36, .34),
    (.97, -.12, .31, .31),
    (1.4, -.22, 0, 0),
  ], dark);
  final spine = [v(0, .05, -.39), v(0, .76, -.85), v(0, .99, -1.37)];
  for (int i = 0; i < 2; i++) {
    final a = spine[i], b = spine[i + 1];
    g.tube(a, b, .36 - i * .065, .28 - i * .05, 0x156778);
    for (int j = 0; j < 4; j++) {
      final u = j * .25;
      g.tube(
        a + (b - a) * u,
        a + (b - a) * (u + .22),
        .385 - u * .08 - i * .064,
        .34 - u * .08 - i * .064,
        j.isOdd ? pearl : 0xadcbde,
        sides: 9,
      );
    }
  }
  g.hull([
    (-2.16, .96, 0, 0),
    (-1.94, .99, .23, .11),
    (-1.64, 1.09, .35, .23),
    (-1.2, 1.15, .36, .31),
    (-.84, 1.24, 0, 0),
  ], pearl);
  g.hull([
    (-2.06, .76, 0, 0),
    (-1.96, .74, .18, .047),
    (-1.32, .82, .32, .13),
    (-1.08, .92, 0, 0),
  ], silver);
  g.tube(v(0, .86, -1.92), v(0, .86, -1.56), .074, .14, cyan);
  for (final s in [-1.0, 1.0]) {
    Vector3 pt(double x, double y, double z) => v(x * s, y, z);
    blade(
      g,
      pt(.25, 1.24, -1.45),
      pt(.52, 1.83, -.44),
      pt(.13, .02, 0),
      pt(0, .12, -.06),
      gold,
      0xc57515,
    );
    blade(
      g,
      pt(.27, 1.03, -1.81),
      pt(.5, 1.34, -.8),
      pt(.07, 0, 0),
      pt(0, .13, 0),
      dark,
      0x105078,
    );
    g.tube(pt(.35, 1.071, -1.71), pt(.44, 1.17, -1.41), .044, .021, aqua);
    blade(
      g,
      pt(.28, .95, -1.58),
      pt(.68, .84, -.61),
      pt(.1, 0, 0),
      pt(0, .11, 0),
      pearl,
      silver,
    );
    for (int k = 0; k < 3; k++) {
      g.tube(
        pt(.17 + .035 * k, .94, -1.96 + .1 * k),
        pt(.16 + .035 * k, .8, -1.96 + .1 * k),
        .036,
        0,
        pearl,
        sides: 5,
      );
    }
    for (int i = 0; i < 5; i++) {
      final z = -.55 + i * .345, x = .45 - .056 * i;
      blade(
        g,
        pt(x, .22, z - .3),
        pt(x + .18, .1, z + .6),
        pt(.2, .06, .01),
        pt(-.045, .285, 0),
        i == 1 ? gold : pearl,
        silver,
      );
      g.tube(pt(x + .16, .05, z), pt(x + .18, .08, z + .33), .034, .009, aqua);
    }
    for (final f in [false, true]) {
      final a = f ? pt(.37, .02, -.36) : pt(.27, -.09, .78);
      final b = f ? pt(.64, -.42, -.14) : pt(.48, -.51, 1.19);
      final c = f ? pt(.63, -.67, -.65) : pt(.49, -.67, 1.64);
      g.tube(a, b, .204, .15, dark);
      g.tube(b, c, .18, .1, silver);
      g.tube(a, a + (b - a) * .78, .243, .2, pearl);
      g.tube(b + (c - b) * .62, c, .136, .104, gold);
      for (int j = -1; j <= 1; j++) {
        final d = c + pt(.093 * j, -.14, -.13);
        g.tube(c, d, .066, .05, dark, sides: 5);
        g.tube(d, d + pt(.025 * j, .04, -.18), .052, 0, pearl, sides: 5);
      }
    }
  }
  for (int i = 0; i < 10; i++) {
    Vector3 tail(double f) =>
        v(.24 * m.sin(f * 4), -.08 - .48 * m.sin(f * 3.4), .76 + 2.75 * f);
    final a = tail(i * .1), b = tail((i + 1) * .1);
    g.tube(a, b, .294 - .025 * i, .24 - .02 * i, i.isEven ? pearl : silver);
    blade(
      g,
      a,
      b + v(0, .4 - .024 * i, .25),
      v(.115, 0, 0),
      v(0, .07, -.09),
      cyan,
      aqua,
    );
  }
  blade(
    g,
    v(-.2, -.04, 3.4),
    v(-.42, .55, 4.19),
    v(.11, 0, 0),
    v(0, .21, -.02),
    gold,
    pearl,
  );
  return g;
}

MeshBuilder knight() {
  final g = MeshBuilder();
  const red = 0xf03227, orange = 0xff751a;
  g.hull([
    (-.43, .31, 0, 0),
    (-.27, .32, .42, .43),
    (.06, .27, .55, .66),
    (.4, .44, .26, .43),
    (.45, .41, 0, 0),
  ], 0x591432);
  g.tube(v(0, .02, 0), v(0, -.36, .11), .297, .26, dark);
  g.tube(v(0, .72, -.25), v(0, 1.38, -.24), .28, .34, dark);
  g.tube(v(0, 1.14, -.25), v(0, 1.44, -.22), .38, .24, red);
  for (final s in [-1.0, 1.0]) {
    Vector3 pt(double x, double y, double z) => v(x * s, y, z);
    g.tube(pt(0, 1.11, -.54), pt(.344, 1.195, -.4), .054, .046, 0xffdf49);
    blade(
      g,
      pt(.25, 1.13, -.28),
      pt(.54, 1.79, .13),
      pt(.11, .03, 0),
      pt(0, .025, .16),
      gold,
      orange,
    );
    g.tube(pt(.03, .42, -.51), pt(.52, .69, -.18), .068, .12, gold);
    g.tube(pt(.28, .42, 0), pt(.78, .49, .03), .25, .29, dark);
    blade(
      g,
      pt(.34, .71, -.3),
      pt(1.1, .88, .45),
      pt(.22, 0, 0),
      pt(0, .34, 0),
      red,
      0xac1f31,
    );
    final hand = pt(.79, -.08, -.67);
    final elbow = pt(.88, .01, .08);
    g.tube(pt(.65, .48, .04), elbow, .17, .15, dark);
    g.tube(elbow, hand, .212, .14, red);
    g.tube(hand, hand + pt(0, .02, -.2), .16, .11, dark);
    final knee = pt(.42, -.87, -.22), heel = pt(.58, -1.3, .64);
    g.tube(pt(.14, -.22, .1), knee, .21, .15, dark);
    g.tube(knee, heel, .228, .12, red);
    g.tube(heel, heel + pt(0, -.18, -.24), .141, .174, dark);
    g.tube(knee, knee + pt(.04, .03, -.14), .174, .093, gold);
    blade(
      g,
      pt(.15, -.24, -.07),
      pt(.69, -.72, .54),
      pt(.23, 0, 0),
      pt(0, .12, .1),
      red,
      orange,
    );
  }
  g.tube(v(.79, .03, .29), v(.75, -.11, -1.29), .06, .074, gold);
  blade(
    g,
    v(.75, -.11, -1.21),
    v(.63, -.11, -3.03),
    v(.07, 0, 0),
    v(0, .21, 0),
    0xffef85,
    orange,
  );
  return g;
}
