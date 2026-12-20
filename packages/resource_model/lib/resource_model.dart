library;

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
  // 以下模型以 +Z 为正面，召唤落定时朝向镜头。
  static const _frontFacingModels = {
    58604027: 'models/legendary_exodia_incarnate.glb',
    10000000: 'models/obelisk_the_tormentor.glb',
    10000020: 'models/slifer_the_sky_dragon.glb',
    10000010: 'models/the_winged_dragon_of_ra.glb',
    79856792: 'models/rainbow_dragon.glb',
    70095154: 'models/cyber_dragon_serpent.glb',
    89631139: 'models/blue_eyes_white_dragon.glb',
    46986414: 'models/dark_magician.glb',
    38033121: 'models/dark_magician_girl.glb',
    74677422: 'models/red_eyes_black_dragon.glb',
    89943723: 'models/elemental_hero_neos_blender.glb',
    86188410: 'models/elemental_hero_wildheart.glb',
    59793705: 'models/elemental_hero_bladedge.glb',
    20721928: 'models/elemental_hero_sparkman.glb',
    84327329: 'models/elemental_hero_clayman.glb',
    79979666: 'models/elemental_hero_bubbleman.glb',
    21844576: 'models/elemental_hero_avian.glb',
    58932615: 'models/elemental_hero_burstinatrix.glb',
  };

  /// 根据卡片密码获取对应的模型资源路径。
  static String? getModelAssetByPassword(int password) =>
      _frontFacingModels[password];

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
        faceCamera: true,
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
