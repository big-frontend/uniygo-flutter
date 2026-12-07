import 'package:duel_room3/field/util/raycast_3d.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart';

void main() {
  // 与默认相机一致的 view/proj（position (0,7.6,8.8) → target (0,0,-0.4)，fovY 50）。
  final view = Matrix4.identity();
  setViewMatrix(
    view,
    Vector3(0, 7.6, 8.8),
    Vector3(0, 0, -0.4),
    Vector3(0, 1, 0),
  );
  const aspect = 16 / 9;
  final proj = Matrix4.identity();
  setPerspectiveMatrix(proj, 50 * 3.14159265 / 180, aspect, 0.1, 200);
  final viewport = Vector2(1600, 900);

  group('screenPointToRay', () {
    test('屏幕中心的射线穿过相机 target 附近', () {
      final ray = screenPointToRay(
        screenPoint: Vector2(800, 450),
        viewportSize: viewport,
        viewMatrix: view,
        projectionMatrix: proj,
      );
      final t = intersectPlaneY(ray, 0);
      expect(t, isNotNull);
      final hit = ray.at(t!);
      // target 投影到 y=0 平面上应为 (0, 0, -0.4) 附近
      expect(hit.x, closeTo(0, 1e-3));
      expect(hit.z, closeTo(-0.4, 1e-3));
    });

    test('屏幕左侧点命中世界 x<0', () {
      final ray = screenPointToRay(
        screenPoint: Vector2(200, 450),
        viewportSize: viewport,
        viewMatrix: view,
        projectionMatrix: proj,
      );
      final hit = ray.at(intersectPlaneY(ray, 0)!);
      expect(hit.x, lessThan(-1));
    });
  });

  group('intersectAabb', () {
    test('命中返回正 t，未命中返回 null', () {
      final box = Aabb3.minMax(Vector3(-0.5, 0, -0.5), Vector3(0.5, 1, 0.5));
      final hitRay = Ray3D(
        origin: Vector3(0, 0.5, 3),
        direction: Vector3(0, 0, -1),
      );
      expect(intersectAabb(hitRay, box), closeTo(2.5, 1e-6));
      final missRay = Ray3D(
        origin: Vector3(5, 0.5, 3),
        direction: Vector3(0, 0, -1),
      );
      expect(intersectAabb(missRay, box), isNull);
      final backRay = Ray3D(
        origin: Vector3(0, 0.5, -3),
        direction: Vector3(0, 0, -1),
      );
      expect(intersectAabb(backRay, box), isNull);
    });
  });

  // 卡面在组件局部空间里恒为 y=0 的矩形；位置/朝向/缩放全烘进世界矩阵。
  // 这套判定取代了各容器自己写的「带旋转的矩形」与「AABB」，所以边界
  // （偏出、背面、退化尺寸）都要钉住。
  group('intersectLocalRect', () {
    double? hit(
      Ray3D ray, {
      Matrix4? localToWorld,
      double width = 2,
      double height = 1,
    }) => intersectLocalRect(
      ray: ray,
      localToWorld: localToWorld ?? Matrix4.identity(),
      width: width,
      height: height,
    );

    test('正上方垂直打下：命中中心，返回 1', () {
      final ray = Ray3D(origin: Vector3(0, 1, 0), direction: Vector3(0, -1, 0));
      expect(hit(ray), closeTo(1, 1e-9));
    });

    test('偏出矩形：null（宽 2 高 1）', () {
      final outX = Ray3D(
        origin: Vector3(1.01, 1, 0),
        direction: Vector3(0, -1, 0),
      );
      expect(hit(outX), isNull);
      final outZ = Ray3D(
        origin: Vector3(0, 1, 0.51),
        direction: Vector3(0, -1, 0),
      );
      expect(hit(outZ), isNull);
      // 边界上算命中。
      final edge = Ray3D(
        origin: Vector3(1, 1, 0.5),
        direction: Vector3(0, -1, 0),
      );
      expect(hit(edge), closeTo(1, 1e-9));
    });

    test('矩阵带平移：命中点跟着卡走', () {
      final moved = Matrix4.translationValues(3, 0, 5);
      final onCard = Ray3D(
        origin: Vector3(3, 1, 5),
        direction: Vector3(0, -1, 0),
      );
      expect(hit(onCard, localToWorld: moved), closeTo(1, 1e-9));
      // 留在原点就落空了。
      final atOrigin = Ray3D(
        origin: Vector3(0, 1, 0),
        direction: Vector3(0, -1, 0),
      );
      expect(hit(atOrigin, localToWorld: moved), isNull);
    });

    test('竖立卡（绕 X 转 90°）：卡面朝 +Z，从正面命中', () {
      final upright = Matrix4.rotationX(3.141592653589793 / 2);
      final front = Ray3D(
        origin: Vector3(0, 0, 2),
        direction: Vector3(0, 0, -1),
      );
      expect(hit(front, localToWorld: upright), closeTo(2, 1e-9));
      // 从上往下打就只剩一条边，落空。
      final top = Ray3D(origin: Vector3(0, 2, 0), direction: Vector3(0, -1, 0));
      expect(hit(top, localToWorld: upright), isNull);
    });

    test('背面（射线朝反方向）不命中', () {
      final ray = Ray3D(
        origin: Vector3(0, -1, 0),
        direction: Vector3(0, -1, 0),
      );
      expect(hit(ray), isNull);
    });

    test('退化尺寸 / 平行射线：null', () {
      final down = Ray3D(
        origin: Vector3(0, 1, 0),
        direction: Vector3(0, -1, 0),
      );
      expect(hit(down, width: 0), isNull);
      expect(hit(down, height: -1), isNull);
      final parallel = Ray3D(
        origin: Vector3(0, 1, 0),
        direction: Vector3(1, 0, 0),
      );
      expect(hit(parallel), isNull);
    });
  });
}
