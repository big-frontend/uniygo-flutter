/// 3D 射线拾取（纯 Dart，可单测）。
///
/// 屏幕坐标 → 世界射线：对 (proj * view) 求逆，把 NDC 近/远点反投影回
/// 世界空间。命中检测提供水平面求交（地砖平面）与 AABB slab 求交（立牌）。
library;

import 'package:vector_math/vector_math.dart';

class Ray3D {
  Ray3D({required Vector3 origin, required Vector3 direction})
    : origin = origin.clone(),
      direction = direction.normalized();

  final Vector3 origin;
  final Vector3 direction;

  Vector3 at(double t) => origin + direction * t;
}

/// 由屏幕点构造世界射线。
///
/// [screenPoint] 为逻辑像素坐标（左上角原点）；[viewportSize] 为视口
/// 逻辑尺寸；[viewMatrix]/[projectionMatrix] 来自 CameraComponent3D。
Ray3D screenPointToRay({
  required Vector2 screenPoint,
  required Vector2 viewportSize,
  required Matrix4 viewMatrix,
  required Matrix4 projectionMatrix,
}) {
  final ndcX = (screenPoint.x / viewportSize.x) * 2 - 1;
  final ndcY = 1 - (screenPoint.y / viewportSize.y) * 2;

  final vp = projectionMatrix.clone()..multiply(viewMatrix);
  final invVp = Matrix4.zero()..copyInverse(vp);

  Vector3 unproject(double ndcZ) {
    final v = invVp.transform3(Vector3(ndcX, ndcY, ndcZ));
    // vector_math 为列主序：w = 矩阵第 3 行 · (x, y, z, 1)。
    final w =
        invVp.entry(3, 0) * ndcX +
        invVp.entry(3, 1) * ndcY +
        invVp.entry(3, 2) * ndcZ +
        invVp.entry(3, 3);
    return v / w;
  }

  final near = unproject(-1);
  final far = unproject(1);
  return Ray3D(origin: near, direction: far - near);
}

/// 射线与水平面 y = [planeY] 求交；不相交（平行或反向）返回 null。
double? intersectPlaneY(Ray3D ray, double planeY) {
  final dy = ray.direction.y;
  if (dy.abs() < 1e-9) return null;
  final t = (planeY - ray.origin.y) / dy;
  return t > 0 ? t : null;
}

/// 世界坐标 → 屏幕逻辑像素（左上角原点）。
///
/// [screenPointToRay] 的逆运算。HUD 组件要「贴着 3D 场地」摆放时必须用它：
/// 场地是 3D 的，它的屏幕边缘随相机改变，硬编码设计稿像素只在默认机位下
/// 成立。返回 null 表示点在相机背后（w ≤ 0），调用方应跳过这一帧。
Vector2? worldToScreen({
  required Vector3 worldPoint,
  required Vector2 viewportSize,
  required Matrix4 viewMatrix,
  required Matrix4 projectionMatrix,
}) {
  final vp = projectionMatrix.clone()..multiply(viewMatrix);
  final p = vp.transform(Vector4(worldPoint.x, worldPoint.y, worldPoint.z, 1));
  final w = p.w;
  if (w <= 1e-9) return null;
  final ndcX = p.x / w;
  final ndcY = p.y / w;
  return Vector2(
    (ndcX * 0.5 + 0.5) * viewportSize.x,
    (1 - (ndcY * 0.5 + 0.5)) * viewportSize.y,
  );
}

/// 射线与 AABB 求交（slab 法）；命中返回进入距离 t，否则 null。
double? intersectAabb(Ray3D ray, Aabb3 box) {
  var tMin = 0.0;
  var tMax = double.infinity;
  for (var axis = 0; axis < 3; axis++) {
    final o = ray.origin.storage[axis];
    final d = ray.direction.storage[axis];
    final min = box.min.storage[axis];
    final max = box.max.storage[axis];
    if (d.abs() < 1e-9) {
      if (o < min || o > max) return null;
      continue;
    }
    var t1 = (min - o) / d;
    var t2 = (max - o) / d;
    if (t1 > t2) {
      final tmp = t1;
      t1 = t2;
      t2 = tmp;
    }
    if (t1 > tMin) tMin = t1;
    if (t2 < tMax) tMax = t2;
    if (tMin > tMax) return null;
  }
  return tMin;
}

/// 射线与「组件局部空间里的 y=0 矩形」求交；命中返回世界距离，否则 null。
///
/// 这是把拾取收口到组件内部的几何基础：组件只需给出自己的世界矩阵和
/// 卡面宽高，位置 / 朝向 / 父级变换 / 缩放全部由矩阵承担，不再需要每种
/// 容器（场上卡槽、手牌扇形、HUD）各写一套带旋转的矩形判定。
///
/// - [localToWorld] 通常是 `component.worldTransformMatrix`（或卡体那层
///   子组件的世界矩阵，竖立卡就挂在那里）；
/// - [width] / [height] 是矩形在**局部空间**的尺寸（缩放应已烘进矩阵）；
/// - 返回值是沿 [Ray3D.direction] 的参数，可直接跨组件比较远近。
double? intersectLocalRect({
  required Ray3D ray,
  required Matrix4 localToWorld,
  required double width,
  required double height,
}) {
  if (width <= 0 || height <= 0) return null;
  final inv = Matrix4.zero();
  try {
    inv.copyInverse(localToWorld);
  } on Object {
    return null;
  }
  // 用两个点变换出方向：`transform3(direction)` 会把平移也算进去，
  // 得到的不是方向向量。
  //
  // 注意 **transform3 会就地修改入参**，必须先 clone——否则第一次调用就把
  // 调用方的 ray 改坏了（同一根射线还要拿去问后面几张卡）。
  final origin = inv.transform3(ray.origin.clone());
  final dir = inv.transform3(ray.origin + ray.direction) - origin;
  if (dir.y.abs() < 1e-9) return null;
  // 逆变换是仿射的，参数 t 与世界射线同尺度，可跨组件比较远近。
  final t = -origin.y / dir.y;
  if (!t.isFinite || t <= 0) return null;
  final x = origin.x + dir.x * t;
  final z = origin.z + dir.z * t;
  if (x.abs() > width / 2 || z.abs() > height / 2) return null;
  return t;
}
