import 'package:duel_room3/field/components/card/astral_sleeve.dart';
import 'dart:ui' as ui;

import 'package:flame_3d/resources.dart';

import 'texture_plane_component.dart';

/// r3 卡背组件（Component3D 贴图平面）。
///
/// 只负责里侧/未知卡的卡背纹理显示；表侧卡面由 CardImage3D 负责，
/// 两者由 CardComponent 根据 faceDown 切换显隐，与 r1 的 CardBack /
/// CardImage 分工一致。
class CardBack extends TexturePlaneComponent {
  CardBack({required super.size, required super.position})
    : super.custom(
        material: UnlitMaterial(albedoColor: const ui.Color(0x00000000)),
      );

  /// 显示共享的卡背纹理。
  void showCardBack() {
    show(AstralSleeve.texture);
  }
}
