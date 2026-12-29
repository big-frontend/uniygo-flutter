import 'package:duel_room2/src/track/highway.dart';
import 'package:duel_room2/src/track/motorcycle.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('路侧网格覆盖整段 48 米，首尾相接', () {
    final mesh = roadsideMesh();
    expect(mesh.aabb.min.z, closeTo(-sectionLength, .001));
    expect(mesh.aabb.max.z, closeTo(0, .001));
    expect(mesh.aabb.min.x, lessThan(-7));
    expect(mesh.aabb.max.x, greaterThan(7));
    expect(mesh.aabb.max.y, greaterThan(6));
    final surface = mesh.surfaces.single;
    expect(surface.positions.every((v) => v.isFinite), isTrue);
    expect(surface.indices.every((i) => i < surface.vertexCount), isTrue);
  });

  test('车轮有真实宽度、等径截面与单个绘制表面', () {
    final wheel = Motorcycle.buildWheel();
    final size = wheel.aabb.max - wheel.aabb.min;
    expect(size.x, inExclusiveRange(.3, .4));
    expect(size.y, closeTo(.71, .001));
    expect(size.z, closeTo(size.y, .001));
    expect(wheel.surfaceCount, 1);
  });
}
