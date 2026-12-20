import 'dart:math' as math;
import 'package:flutter/material.dart' show Color;
import 'package:flutter_scene/scene.dart' as s;
import 'package:vector_math/vector_math.dart' as v;

/// 每个登台实例独立的召唤法阵、光柱与旋转粒子，结束后整体移除。
class SummonArrival {
  SummonArrival(Color accent) {
    final color = v.Vector4(accent.r, accent.g, accent.b, 1);
    _ringMaterial = s.UnlitMaterial()..baseColorFactor = color;
    _beamMaterial = s.UnlitMaterial()
      ..baseColorFactor = v.Vector4(accent.r, accent.g, accent.b, 0.12)
      ..alphaMode = s.AlphaMode.blend;
    _ring = s.Node(
      mesh: s.Mesh(
        s.RingGeometry(innerRadius: 1.0, outerRadius: 1.07, segments: 96),
        _ringMaterial,
      ),
    );
    root.add(_ring);
    _beam = s.Node(
      mesh: s.Mesh(
        s.CylinderGeometry(
          bottomRadius: 0.9,
          topRadius: 0.65,
          height: 1,
          radialSegments: 32,
          topCap: false,
          bottomCap: false,
        ),
        _beamMaterial,
      ),
    );
    root.add(_beam);
    final spark = s.Mesh(
      s.SphereGeometry(radius: 0.035, segments: 6, rings: 4),
      _ringMaterial,
    );
    for (var i = 0; i < 18; i++) {
      final node = s.Node(mesh: spark);
      root.add(node);
      _sparks.add(node);
    }
  }
  final root = s.Node(name: 'Summon arrival');
  late final s.Node _ring, _beam;
  late final s.UnlitMaterial _ringMaterial, _beamMaterial;
  final _sparks = <s.Node>[];
  double age = 0;
  bool get done => age >= 1.65;
  void tick(double dt, v.Vector3 at) {
    age += dt;
    final t = (age / 1.65).clamp(0.0, 1.0);
    root.localTransform = v.Matrix4.translationValues(at.x, 0.04, at.z);
    final radius = 0.5 + t * 1.5;
    _ring.localTransform = v.Matrix4.diagonal3Values(radius, 1, radius);
    _ringMaterial.baseColorFactor.w = 1 - t;
    _ringMaterial.alphaMode = s.AlphaMode.blend;
    final h = 3.8 * math.sin(math.pi * t);
    _beam.localTransform = v.Matrix4.translationValues(0, h / 2, 0)
      ..scaleByDouble(1, math.max(0.001, h), 1, 1);
    _beamMaterial.baseColorFactor.w = 0.15 * (1 - t);
    for (var i = 0; i < _sparks.length; i++) {
      final theta = i * math.pi * 2 / _sparks.length + t * 4;
      _sparks[i].localTransform = v.Matrix4.translationValues(
        math.cos(theta) * (0.8 + t * 0.8),
        t * 3 + (i % 3) * 0.12,
        math.sin(theta) * (0.8 + t * 0.8),
      );
    }
  }
}
