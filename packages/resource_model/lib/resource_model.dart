library resource_model;

export 'src/glb_mesh_loader.dart';
export 'src/glb_dragon_rig.dart';
export 'src/procedural_dragon_rig.dart';

import 'dart:ui';
import 'package:flame/components.dart';
import 'package:flame_3d/components.dart';
import 'src/glb_dragon_rig.dart';
import 'src/procedural_dragon_rig.dart';

/// 资源模型包对外提供的核心接口。
class ResourceModel {
  /// 根据卡片密码获取对应的模型资源路径。
  static String? getModelAssetByPassword(int password) {
    // 电子龙卡密: 70095154
    if (password == 70095154) {
      return 'models/cyber_dragon.glb';
    }
    // 元素英雄 新宇侠: 89943723
    if (password == 89943723) {
      return 'models/elemental_hero_neos.glb';
    }
    // 其他如青眼白龙(89631139)目前主要使用程序化 Rig 换色，
    // 如果后续有 GLB 模型，在此添加映射。
    return null;
  }

  /// 创建一个模型渲染 Rig。
  static Component3D createModelRig({
    required int password,
    required void Function() onCompleted,
    Vector3? basePosition,
    bool loop = false,
    Color? metalColor,
    Color? jointColor,
    Color? glowColor,
  }) {
    final assetPath = getModelAssetByPassword(password);
    if (assetPath != null) {
      return GlbModelRig(
        assetPath: assetPath,
        onCompleted: onCompleted,
        basePosition: basePosition,
        loop: loop,
      );
    }

    // 回退到程序化 Rig (CyberDragonRig 的换色版)
    return ProceduralDragonRig(
      onCompleted: onCompleted,
      basePosition: basePosition,
      loop: loop,
      metalColor: metalColor,
      jointColor: jointColor,
      glowColor: glowColor,
    );
  }
}
