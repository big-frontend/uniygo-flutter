import 'dart:math' as math;
import 'dart:ui';

import 'package:flame_3d/camera.dart';
import 'package:flame_3d/components.dart';
import 'package:flame_3d/game.dart';
import 'package:flame_3d/graphics.dart';

import 'companions.dart';
import 'highway.dart';
import 'motorcycle.dart';

/// Racing takes place in rider-relative coordinates. +Y is up, -Z is
/// forward, and all distances are in metres.
class RidingGame extends FlameGame3D<World3D, CameraComponent3D> {
  RidingGame._()
    : super(
        world: World3D(),
        camera: CameraComponent3D(
          fovY: 48,
          position: Vector3(0, 1.85, 6.6),
          target: Vector3(0, 1.1, 0),
        ),
      );

  static Future<RidingGame> create() async {
    await GpuBackend.initialize();
    return RidingGame._();
  }

  bool dragon = false;
  bool knight = false;
  bool motion = true;
  int speed = 146;
  double _distance = 0;
  final _dragon = Beast(false), _knight = Beast(true);
  double _lane = -1;
  double _steering = -1;
  late final Motorcycle _player;
  late final Motorcycle _rival;
  late final MeshComponent _shadow, _rivalShadow;
  final _sections = <(MeshComponent, MeshComponent)>[];

  void steer(double delta) {
    _steering = (_steering + delta * 8).clamp(-2.6, .25);
  }

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    final sky = await skylineMesh();
    final road = await asphaltMesh();
    final edge = roadsideMesh();
    final wheel = Motorcycle.buildWheel();
    final shadow = contactShadow();
    _player = Motorcycle(rival: false, wheel: wheel);
    _rival = Motorcycle(rival: true, wheel: wheel);
    _shadow = MeshComponent(mesh: shadow);
    _rivalShadow = MeshComponent(mesh: shadow);
    for (var i = 0; i < 6; i++) {
      _sections.add((MeshComponent(mesh: road), MeshComponent(mesh: edge)));
    }
    await world.addAll([
      MeshComponent(mesh: sky),
      for (final (road, edge) in _sections) ...[road, edge],
      _dragon,
      _knight,
      _player,
      _rival,
      _shadow,
      _rivalShadow,
    ]);
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (!isLoaded) return;
    final step = math.min(dt, .06);
    final blend = motion ? 1 - math.exp(-step * 5.4) : 1.0;
    if (motion) _distance += step * speed / 3.6;
    // Wrap behind the camera. Adjacent pieces always share a seam.
    for (final (i, (road, edge)) in _sections.indexed) {
      // flame_3d 0.3.2 Transform3D.z assigns its old value. Update the vector.
      final z = 10 + _distance % sectionLength - i * sectionLength;
      road.position.setValues(0, 0, z);
      edge.position.setValues(0, 0, z);
    }
    final target = _steering;
    _lane += (target - _lane) * blend;
    final drift = math.sin(_distance * .022);
    _player.position.setValues(_lane + .09 * drift, 0, 0);
    _player.rotation.setEuler(
      0,
      0,
      (.19 * (_lane - target)).clamp(-.25, .25) + .026 * drift,
    );
    _rival.position.setValues(
      1.28 - .19 * drift,
      0,
      -3.7 - math.sin(_distance * .015),
    );
    _rival.rotation.setEuler(0, 0, -.065 * drift);
    _shadow.position.setFrom(_player.position);
    _rivalShadow.position.setFrom(_rival.position);
    _player.roll(_distance);
    _rival.roll(_distance - _rival.z);
    // The chase camera stays low. Keep the riders in the gap between
    // the two screen-space formations even when the player steers.
    final offset = (_lane + 1) * .78;
    camera.position.setValues(offset, 2.12, 7.55);
    camera.target.setValues(offset, .78, 0);
    final t = _distance / 48;
    _dragon.position.setValues(
      dragon ? offset - 3.63 - .12 * drift : 100,
      1.24 + .08 * math.sin(t * 4.6),
      -2.1,
    );
    _dragon.rotation.setEuler(
      -1.17 - .10 * math.cos(t * 1.86),
      .06 * math.sin(t * 4.6),
      -.10,
    );
    _knight.position.setValues(
      knight ? offset + 3.71 + .12 * drift : 100,
      1.22 + .09 * math.sin(t * 4 + 2),
      -2.32,
    );
    _knight.rotation.setEuler(1.22 + .13 * drift, -.07, -.1);
    for (final beast in [_dragon, _knight]) {
      beast.scale.setValues(.73, .73, .73);
      beast.flap(t, 0);
    }
  }

  // Draw emissive bloom after the depth pass, anchored to the moving
  // exhausts in world space, so trails follow the side camera and bike lean.
  @override
  void render(Canvas canvas) {
    super.render(canvas);
    if (!isLoaded) return;
    final vp = camera.viewProjectionMatrix;
    final paint = Paint()..blendMode = BlendMode.plus;
    for (final bike in [_rival, _player]) {
      Offset project(double x, double y, double z) {
        final world = bike.worldTransformMatrix.transform3(Vector3(x, y, z));
        final ndc = vp.perspectiveTransform(world);
        return Offset((ndc.x + 1) * size.x / 2, (1 - ndc.y) * size.y / 2);
      }

      final glow = bike.rival
          ? const Color(0xffff9e36)
          : const Color(0xff38dfff);
      for (final sign in [-1.0, 1.0]) {
        final a = project(sign * .323, .759, 1.052);
        final b = project(sign * .36, .52, 2.14 + (speed - 146) * .012);
        final r = (project(sign * .45, .759, 1.052) - a).distance;
        paint.shader = Gradient.radial(a, r * 2.25, [
          glow.withValues(alpha: .84),
          glow.withValues(alpha: 0),
        ]);
        canvas.drawCircle(a, r * 2.25, paint);
        final n = Offset.fromDirection((b - a).direction + math.pi / 2, r);
        for (final scale in [1.0, .44]) {
          final offset = n * scale;
          paint.shader = Gradient.linear(a, b, [
            glow.withValues(alpha: .45),
            glow.withValues(alpha: 0),
          ]);
          canvas.drawPath(
            Path()..addPolygon([
              a - offset,
              a + offset,
              b + offset * .46,
              b - offset * .46,
            ], true),
            paint,
          );
        }
      }
    }
  }

  @override
  Color backgroundColor() => const Color(0xff343653);
}
