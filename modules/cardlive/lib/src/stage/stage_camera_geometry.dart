import 'dart:math' as math;
import 'package:vector_math/vector_math.dart' as vm;

/// 球面轨道允许俯仰完整绕行；up 向量随轨道转动，在正上/正下方也不退化。
vm.Vector3 stageOrbitOffset(double yaw, double pitch, double radius) =>
    vm.Vector3(
      math.sin(yaw) * radius * math.cos(pitch),
      math.sin(pitch) * radius,
      math.cos(yaw) * radius * math.cos(pitch),
    );

vm.Vector3 stageOrbitUp(double yaw, double pitch) => vm.Vector3(
  -math.sin(yaw) * math.sin(pitch),
  math.cos(pitch),
  -math.cos(yaw) * math.sin(pitch),
);

double stageWheelZoom(double zoom, double delta) =>
    (zoom * math.exp(-delta.clamp(-1000.0, 1000.0) * 0.0015)).clamp(0.5, 2.2);

/// 按八个包围盒角点约束透视投影，让模型在当前轨道和视口中完整入画。
/// [target] 可以与包围盒中心不同，以兼容镜头平滑移向新目标的过程。
double stageFrameDistance(
  vm.Aabb3 bounds, {
  required double yaw,
  required double pitch,
  required double aspect,
  vm.Vector3? target,
  double fovRadiansY = math.pi / 4,
  double margin = 1.15,
}) {
  final center = target ?? bounds.center;
  final direction = stageOrbitOffset(yaw, pitch, 1);
  final up = stageOrbitUp(yaw, pitch);
  final right = up.cross(direction);
  final tanY = math.tan(fovRadiansY / 2);
  final tanX = tanY * math.max(aspect, 0.01);
  var distance = 0.5;
  for (var i = 0; i < 8; i++) {
    final corner =
        vm.Vector3(
          i & 1 == 0 ? bounds.min.x : bounds.max.x,
          i & 2 == 0 ? bounds.min.y : bounds.max.y,
          i & 4 == 0 ? bounds.min.z : bounds.max.z,
        ) -
        center;
    final projected = math.max(
      corner.dot(right).abs() / tanX,
      corner.dot(up).abs() / tanY,
    );
    distance = math.max(
      distance,
      corner.dot(direction) + projected * margin + 0.12,
    );
  }
  return distance;
}
