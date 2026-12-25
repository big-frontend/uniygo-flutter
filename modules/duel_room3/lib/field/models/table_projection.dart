import 'dart:math' as math;
import 'package:flutter/widgets.dart';
import 'package:vector_math/vector_math.dart' as vm;

import 'field_layout.dart';

/// 截取默认相机在指定高度的 XZ 平面。Flutter Transform 用同一矩阵反算命中。
abstract final class TableProjection {
  static const unit = 200.0;
  static const extent = 8 * unit;

  static Matrix4 plane(Size viewport, double elevation) {
    final camera =
        vm.makePerspectiveMatrix(
          Field3DLayout.fovYForAspect(viewport.aspectRatio) * math.pi / 180,
          viewport.aspectRatio,
          .01,
          1000,
        )..multiply(
          vm.makeViewMatrix(
            Field3DLayout.defaultCameraPosition,
            Field3DLayout.defaultCameraTarget,
            vm.Vector3(0, 1, 0),
          ),
        );
    final result = Matrix4.identity();
    void row(int index, double scale) {
      result.setEntry(index, 0, camera.entry(index, 0) * scale / unit);
      result.setEntry(index, 1, camera.entry(index, 2) * scale / unit);
      result.setEntry(
        index,
        3,
        (camera.entry(index, 1) * elevation + camera.entry(index, 3)) * scale,
      );
    }

    row(0, viewport.width / 2);
    row(1, -viewport.height / 2);
    row(3, 1);
    return result;
  }
}
