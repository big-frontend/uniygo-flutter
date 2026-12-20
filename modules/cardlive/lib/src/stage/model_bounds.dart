import 'package:flutter_scene/scene.dart' as scene;
import 'package:vector_math/vector_math.dart' as vm;

/// 只汇总实际网格；空的挂点、灯光标记不会令整个模型变成「无界」。
/// 包含导入根节点的坐标轴变换，避免 Z 轴翻转后中心偏移。
vm.Aabb3? stageModelBounds(scene.Node root) {
  vm.Aabb3? result;
  void visit(scene.Node node) {
    final mesh = node.mesh;
    final local = mesh == null ? null : mesh.localBounds ?? _bindBounds(mesh);
    if (local != null) {
      final world = vm.Aabb3.copy(local)..transform(node.globalTransform);
      if (result == null) {
        result = world;
      } else {
        result!.hull(world);
      }
    }
    for (final child in node.children) {
      visit(child);
    }
  }

  visit(root);
  return result;
}

// flutter_scene 为避免裁掉活动中的翅膀，不给蒙皮网格设置剔除盒。
// 仅为舞台取景缓存绑定姿态尺寸，不把静态盒写回渲染器。
final _bindCache = Expando<vm.Aabb3>();

vm.Aabb3? _bindBounds(scene.Mesh mesh) {
  final cached = _bindCache[mesh];
  if (cached != null) return cached;
  vm.Aabb3? box;
  final point = vm.Vector3.zero();
  for (final part in mesh.primitives) {
    if (!part.geometry.isReadable) continue;
    final xyz = part.geometry.extractMeshData().positions;
    for (var i = 0; i < xyz.length; i += 3) {
      point.setValues(xyz[i], xyz[i + 1], xyz[i + 2]);
      box ??= vm.Aabb3.minMax(point, point);
      box.hullPoint(point);
    }
  }
  return _bindCache[mesh] = box;
}
