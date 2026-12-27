import 'dart:ui' as ui;

import 'package:flame_3d/components.dart';
import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';

import 'ground_panel_component.dart';
import '../models/field_layout.dart';
import 'zone/zone_paint.dart';

/// 悬浮场地的金属框与实体底座，镜头推近时仍有可见的侧壁和发光夹层。
class ArenaComponent extends GroundPanelComponent {
  ArenaComponent()
    : super(
        designWidth: 1600,
        designHeight: 1200,
        worldPerDesignPx: 1 / 200,
        pixelRatio: 1,
        position: Vector3(0, -.014, 0),
      );

  @override
  void paintComponent(ui.Canvas canvas, ui.Size size) =>
      ArenaArt.chassis(canvas, size);

  @override
  Future<void> onLoad() async {
    scale.x = Field3DLayout.cellW;
    scale.z = Field3DLayout.cellD;
    await super.onLoad();
    for (final (y, h, w, d, color) in [
      (-.09, .13, 7.18, 5.2, const ui.Color(0xff152341)),
      (-.16, .04, 7.12, 5.16, ArenaArt.ice),
      (-.21, .06, 7.06, 5.12, const ui.Color(0xff29344c)),
    ]) {
      await add(
        MeshComponent(
          position: Vector3(0, y, 0),
          mesh: CuboidMesh(
            size: Vector3(w, h, d),
            material: UnlitMaterial(albedoColor: color),
          ),
        ),
      );
    }
  }
}
