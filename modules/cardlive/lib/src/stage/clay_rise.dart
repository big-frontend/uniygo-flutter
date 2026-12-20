import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_scene/scene.dart' as scene;
import 'package:vector_math/vector_math.dart' as v;
import 'stage_entrance.dart';

/// 形成面以下的顶点已经定型，以上部分收束在不断上升的泥团里。
/// 使用独立的动态网格，不改动模板或角色的蒙皮缓冲区。
class ClayRise extends StageEntrance {
  final scene.Node instance;
  final _parts =
      <
        ({
          scene.Node source,
          scene.Node node,
          scene.MeshGeometry geo,
          Float32List rest,
          Float32List current,
        })
      >[];
  final _pool = scene.Node();
  final _clods = <scene.Node>[];
  double _low = double.infinity, _high = double.negativeInfinity;

  ClayRise(this.instance) {
    void copy(scene.Node source) {
      final mesh = source.mesh;
      if (mesh != null) {
        for (final primitive in mesh.primitives) {
          final data = primitive.geometry.extractMeshData();
          final rest = Float32List.fromList(data.positions);
          for (var i = 1; i < rest.length; i += 3) {
            _low = math.min(_low, rest[i]);
            _high = math.max(_high, rest[i]);
          }
          // GLB 和舞台原生几何的正面绕序相反，只翻转副本的三角形。
          final indices = data.indices!;
          for (var i = 0; i < indices.length; i += 3) {
            final first = indices[i];
            indices[i] = indices[i + 1];
            indices[i + 1] = first;
          }
          final geo = scene.MeshGeometry.fromMeshData(
            data,
            storage: scene.GeometryStorage.updatable,
          );
          final node = scene.Node(mesh: scene.Mesh(geo, primitive.material));
          effects.add(node);
          _parts.add((
            source: source,
            node: node,
            geo: geo,
            rest: rest,
            current: data.positions,
          ));
        }
      }
      for (final child in source.children) {
        copy(child);
      }
    }

    copy(instance);
    final clay = scene.PhysicallyBasedMaterial()
      ..baseColorFactor = v.Vector4(.23, .135, .083, 1)
      ..metallicFactor = 0
      ..roughnessFactor = .42;
    final stone = scene.PhysicallyBasedMaterial()
      ..baseColorFactor = v.Vector4(.18, .155, .178, 1)
      ..metallicFactor = 0
      ..roughnessFactor = .55;
    final sphere = scene.SphereGeometry(radius: 1, segments: 16, rings: 10);
    final wet = scene.Mesh(sphere, clay), dry = scene.Mesh(sphere, stone);
    effects.add(_pool);
    for (var i = 0; i < 16; i++) {
      final a = i * 2.4;
      final r = i == 0 ? 0.0 : .5 + .38 * math.sin(i * 9.61);
      final width = i == 0 ? 1.05 : .32 + .13 * math.sin(i);
      _pool.add(
        scene.Node(
          mesh: wet,
          localTransform:
              v.Matrix4.translationValues(r * math.cos(a), 0, r * math.sin(a))
                ..rotateY(a)
                ..scaleByDouble(
                  width,
                  .075 + .04 * math.cos(a),
                  width * .82,
                  1,
                ),
        ),
      );
    }
    for (var i = 0; i < 24; i++) {
      final clod = scene.Node(mesh: i % 3 == 0 ? dry : wet);
      effects.add(clod);
      _clods.add(clod);
    }
    instance.visible = false;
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
  void tickEffects(double t, v.Vector3 slot) {
    final front = heightAt(t);
    final span = _high - _low;
    for (final p in _parts) {
      p.node.visible = front > 0;
      if (!p.node.visible) continue;
      p.node.localTransform = p.source.globalTransform;
      final rest = p.rest, current = p.current;
      for (var i = 0; i < rest.length; i += 3) {
        final h = (rest[i + 1] - _low) / span;
        final mix = formed(h, front * 1.07);
        final width = .04 + .96 * mix;
        current[i] = rest[i] * width;
        current[i + 2] = rest[i + 2] * width;
        current[i + 1] =
            _low +
            span * (math.min(h, front) + (h - front).clamp(0.0, .12) * .28);
      }
      p.geo.updatePositions(current);
    }
    final spread = entranceEase(t, 0, .65) * (1 - entranceEase(t, 1.0, 4.2));
    _pool.visible = spread > 0;
    _pool.localTransform = v.Matrix4.translation(slot + v.Vector3(0, .06, 0))
      ..scaleByDouble(spread, spread, spread, 1);
    final mass = entranceEase(t, .27, .84) * (1 - entranceEase(t, 3.45, 4.14));
    for (var i = 0; i < _clods.length; i++) {
      final clod = _clods[i];
      clod.visible = mass > 0;
      if (!clod.visible) continue;
      final angle = i * 2.4 + t * 1.7;
      final wave = .5 + .5 * math.sin(t * 5 + i * 4);
      final radius = (.26 + .24 * math.sin(i * 4.5)) * mass;
      final size = (.11 + wave * .16) * mass;
      clod.localTransform = v.Matrix4.translationValues(
        slot.x + radius * math.cos(angle),
        .08 + front * 2.35 + wave * .1,
        slot.z + radius * math.sin(angle),
      )..scaleByDouble(size, size * (.84 + wave * .56), size, 1);
    }
  }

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
