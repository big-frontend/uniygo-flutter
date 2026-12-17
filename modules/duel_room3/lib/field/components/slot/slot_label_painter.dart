import 'dart:ui' as ui;

import 'package:duel_room3/field/components/slot/slot_label.dart';

/// 把卡槽短码画成**透明底**贴图，由 [SlotComponent] 自己烘焙并贴在场地垫上。
///
/// 只用 `dart:ui` 的 Canvas/Paragraph，不依赖 flame，纹理烘焙一次后
/// 整场复用。标识是玩家向的场地印刷字：字号按世界尺寸反算，透视压扁后
/// 仍能读出 `M1` / `ST2` / `BANISH`。
abstract final class SlotLabelPainter {
  /// 贴图像素尺寸（宽高比 = [worldWidth] / [worldHeight]）。
  static const int textureWidth = 300;
  static const int textureHeight = 110;

  /// 标识贴片的世界尺寸（宽 × 高）。
  static const double worldWidth = 0.60;
  static const double worldHeight = 0.22;

  /// 标识离地高度：高于卡位填充与边框，又远低于卡牌底面。
  static const double worldY = 0.0075;

  /// 烘焙一张短码贴图。
  static Future<ui.Image> paint(SlotLabel label) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final accent = ui.Color(label.accentArgb);

    final builder =
        ui.ParagraphBuilder(
          ui.ParagraphStyle(
            textAlign: ui.TextAlign.center,
            fontSize: 64,
            fontWeight: ui.FontWeight.w700,
            fontFamily: 'monospace',
            maxLines: 1,
          ),
        )..pushStyle(
          ui.TextStyle(
            color: accent.withValues(alpha: 0.86),
            letterSpacing: 2,
            shadows: [
              ui.Shadow(color: accent.withValues(alpha: 0.38), blurRadius: 10),
            ],
          ),
        );
    builder.addText(label.code);
    final paragraph = builder.build()
      ..layout(ui.ParagraphConstraints(width: textureWidth.toDouble()));
    canvas.drawParagraph(
      paragraph,
      ui.Offset(0, (textureHeight - paragraph.height) / 2),
    );

    return recorder.endRecording().toImage(textureWidth, textureHeight);
  }
}
