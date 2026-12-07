import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame_3d/core.dart';

import '../../theme/cyber_palette.dart';
import 'ground_panel_component.dart';
import 'zone/zone_grid_component.dart';

/// 决斗场氛围底板：设计稿 F00 的暗场 + 边缘冷光。
///
/// 场地本身由 [ZoneGridComponent] 的 5×7 网格承担，这里只保留一张铺满视野
/// 的暗色地面纹理做氛围，颜色向 [CyberPalette.voidBlack] 收边。
///
/// 复用 [GroundPanelComponent]：平铺朝向、尺寸换算、烘焙与热重载重烘都在基类，
/// 这里只实现 [paintComponent]。
class ArenaComponent extends GroundPanelComponent {
  ArenaComponent()
    : super(
        // 1024² 贴图铺 120×120 世界单位：1 设计 px = 0.1171875 世界单位。
        designWidth: 1024,
        designHeight: 1024,
        worldPerDesignPx: 120 / 1024,
        pixelRatio: 1,
        // 压在场地贴片下方，避免 z-fighting。
        position: Vector3(0, -0.04, 0),
      );

  @override
  void paintComponent(ui.Canvas canvas, ui.Size size) {
    final s = size.width;
    final center = ui.Offset(s / 2, s / 2);

    canvas.drawRect(
      ui.Rect.fromLTWH(0, 0, s, s),
      ui.Paint()
        ..shader = ui.Gradient.radial(
          center,
          s * 0.62,
          [
            const ui.Color(0xFF0A1626),
            const ui.Color(0xFF050B16),
            CyberPalette.voidBlack,
          ],
          [0.0, 0.48, 1.0],
        ),
    );

    final rng = math.Random(2077);
    for (var i = 0; i < 6; i++) {
      final color = switch (i % 3) {
        0 => CyberPalette.cyan,
        1 => CyberPalette.magenta,
        _ => CyberPalette.violet,
      };
      final paint = ui.Paint()
        ..color = color.withValues(alpha: 0.012 + rng.nextDouble() * 0.018)
        ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, 140);
      final angle = rng.nextDouble() * math.pi * 2;
      final radius = s * (0.32 + rng.nextDouble() * 0.16);
      canvas.drawCircle(
        ui.Offset(
          center.dx + math.cos(angle) * radius,
          center.dy + math.sin(angle) * radius,
        ),
        s * (0.10 + rng.nextDouble() * 0.14),
        paint,
      );
    }
  }
}
