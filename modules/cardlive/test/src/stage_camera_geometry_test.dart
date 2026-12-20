import 'dart:math' as math;
import 'package:cardlive/src/stage/stage_camera_geometry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart' as vm;

void main() {
  test('特写在宽窄屏和各环绕角度中完整容纳高、宽、深及偏心模型', () {
    for (final size in [
      vm.Vector3(1, 4, 1),
      vm.Vector3(6, 2, 1),
      vm.Vector3(2, 2, 5),
    ]) {
      final center = vm.Vector3(3, 2, -4);
      final bounds = vm.Aabb3.minMax(center - size / 2, center + size / 2);
      for (final aspect in [0.45, 1.0, 2.4]) {
        for (final yaw in [0.0, 0.7, 2.0]) {
          for (final pitch in [0.15, math.pi / 2, math.pi, -math.pi / 2]) {
            // 镜头中心仍在平滑移动时也不能裁切被点击的模型。
            final target = center + vm.Vector3(0.3, -0.2, 0.1);
            final distance = stageFrameDistance(
              bounds,
              yaw: yaw,
              pitch: pitch,
              aspect: aspect,
              target: target,
            );
            final direction = stageOrbitOffset(yaw, pitch, 1);
            final up = stageOrbitUp(yaw, pitch);
            final right = up.cross(direction);
            for (var i = 0; i < 8; i++) {
              final corner =
                  vm.Vector3(
                    i & 1 == 0 ? bounds.min.x : bounds.max.x,
                    i & 2 == 0 ? bounds.min.y : bounds.max.y,
                    i & 4 == 0 ? bounds.min.z : bounds.max.z,
                  ) -
                  target;
              final depth = distance - corner.dot(direction);
              expect(depth, greaterThan(0.1));
              expect(
                corner.dot(up).abs() / (depth * math.tan(math.pi / 8)),
                lessThanOrEqualTo(1 / 1.15 + 1e-5),
              );
              expect(
                corner.dot(right).abs() /
                    (depth * math.tan(math.pi / 8) * aspect),
                lessThanOrEqualTo(1 / 1.15 + 1e-5),
              );
            }
          }
        }
      }
    }
  });
  test('滚轮向上拉近、向下拉远并限制极端缩放', () {
    expect(stageWheelZoom(1, -120), greaterThan(1));
    expect(stageWheelZoom(1, 120), lessThan(1));
    expect(stageWheelZoom(2.2, -10000), 2.2);
    expect(stageWheelZoom(0.5, 10000), 0.5);
    expect(stageWheelZoom(stageWheelZoom(1, 120), -120), closeTo(1, 1e-6));
  });
  test('垂直平面完整绕行 360 度，正上正下视角不退化', () {
    const radius = 4.6;
    for (final yaw in [0.0, 0.8, -2.0]) {
      for (var step = 0; step <= 360; step++) {
        final pitch = step * math.pi / 180;
        final offset = stageOrbitOffset(yaw, pitch, radius);
        final up = stageOrbitUp(yaw, pitch);
        expect(offset.length, closeTo(radius, 1e-5));
        expect(up.length, closeTo(1, 1e-5));
        expect(offset.normalized().dot(up), closeTo(0, 1e-5));
      }
      expect(
        (stageOrbitOffset(yaw, 2 * math.pi, radius) -
                stageOrbitOffset(yaw, 0, radius))
            .length,
        lessThan(1e-5),
      );
    }
  });
}
