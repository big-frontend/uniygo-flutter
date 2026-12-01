import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame_3d/components.dart';
import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';

import '../../theme/cyber_palette.dart';

/// 决斗场氛围底板：设计稿 F00 的暗场 + 边缘冷光。
///
/// 旧样式（悬浮方台 / 双层霓虹边框 / 法阵环 / 四角光柱 / 城市天际线穹顶）
/// 已按设计稿移除：场地本身由 [ZoneGridComponent] 的 5×7 网格承担，
/// 这里只保留一张铺满视野的暗色地面纹理做氛围，颜色向 [CyberPalette.voidBlack]
/// 收边，与场景背景无缝衔接。
class ArenaComponent extends Component3D {
  ArenaComponent();

  @override
  Future<void> onLoad() async {
    await add(
      MeshComponent(
        mesh: PlaneMesh(
          size: Vector2(120, 120),
          material: UnlitMaterial(
            albedoTexture: await ImageTexture.create(_buildAmbience()),
          ),
        ),
        // 压在场地贴片下方，避免 z-fighting。
        position: Vector3(0, -0.04, 0),
      ),
    );
  }

  /// 1024² 氛围纹理：中心冷青微光 → 四周沉入近黑，
  /// 叠加少量品红/紫/青的大半径柔光（低透明度，只做暗示）。
  ///
  /// 设计稿 F00 的场地外是**近黑**（(8,20,35)），只有左缘一道品红辉光、
  /// 右缘一道青辉光。之前 10 个 3.5~8% 的色斑铺满整张底板，实机看是
  /// 一片紫雾，把平铺的霓虹网格压得没有对比；这里减到 6 个、α 压到
  /// 2%，并把色斑推到底板外围（中心留给场地）。
  static ui.Image _buildAmbience({int size = 1024}) {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final s = size.toDouble();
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
      // 色斑推到底板外围：中心 50% 区域留给场地本身。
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
    return recorder.endRecording().toImageSync(size, size);
  }
}
