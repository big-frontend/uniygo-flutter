import 'dart:ui' as ui;

import 'player_status_spec.dart';

/// 名牌 / 状态条的贴图烘焙（纯 Dart，不依赖 flame）。
///
/// 设计稿的形状是「**直角面板 + 左缘 3px 实心竖条**」（`588:387` /
/// `588:389`）：竖条与描边同色，但竖条是不透明的实心块——它是整块牌
/// 唯一的强对比，描边只是 0.9px 的细线。早期实现只有渐变描边、没有竖条，
/// 实机上名牌看上去像一圈发虚的框。
///
/// 描边本身是**横向渐隐**的：左缘最亮、右缘几乎熄灭（受光侧）。用两层
/// 叠出来——一层渐变填充 + 一层沿左窄条的实心描边——而不是 uniform border。
class PlayerStatusPainter {
  PlayerStatusPainter({
    required this.label,
    required this.accent,
    required this.width,
    required this.height,
    this.cornerRadius = 5,
    this.fontSize = 10,
    this.barWidth = PlayerStatusSpec.plateBarWidth,
    this.edgeBase = PlayerStatusSpec.plateEdgeBase,
    this.edgeBoost = PlayerStatusSpec.plateEdgeBoost,
    this.topEdgeAlpha = PlayerStatusSpec.plateTopEdgeAlpha,
    this.bodyTop = PlayerStatusSpec.plateBodyTop,
    this.bodyBottom = PlayerStatusSpec.plateBodyBottom,
  });

  /// 牌面文字（`名字 · LP 8000 · HAND 5 · DECK 31`）。
  String label;

  /// 描边 / 竖条的颜色（对方品红、我方青）。
  ui.Color accent;

  final double width;
  final double height;

  /// 圆角。设计稿名牌的角比图例更方一些（约 5）。
  final double cornerRadius;

  final double fontSize;

  /// 左缘实心竖条宽度。
  final double barWidth;

  /// 受光侧竖边的提亮 alpha（受光边满亮 → 45% 处开始掉 → 背光边只剩 1/3）。
  final double edgeBase;

  /// 左缘竖条的不透明度。设计稿里竖条的实测色就是「描边色 × 0.95」压在
  /// 底色上的结果（对方 (186,49,123)）。
  final double edgeBoost;

  /// 上边单独补一条近恒定的亮线（设计稿上边几乎不随 x 衰减）。
  final double topEdgeAlpha;

  /// 底面渐变的上下两色（左紫右藏青的横向渐变）。
  final ui.Color bodyTop;
  final ui.Color bodyBottom;

  static const List<double> _fadeStops = [0.0, 0.45, 1.0];

  void paint(ui.Canvas canvas) {
    final rect = ui.Rect.fromLTWH(0, 0, width, height);
    final rrect = ui.RRect.fromRectAndRadius(
      rect.deflate(0.75),
      ui.Radius.circular(cornerRadius),
    );

    // 底面：横向渐变（左紫右藏青），与设计稿的「左受光」一致。
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(rect, ui.Radius.circular(cornerRadius)),
      ui.Paint()
        ..shader = ui.Gradient.linear(rect.centerLeft, rect.centerRight, [
          bodyTop,
          bodyBottom,
        ]),
    );

    // 描边：左亮右暗的横向渐隐。
    canvas.drawRRect(
      rrect,
      ui.Paint()
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..shader = ui.Gradient.linear(rect.centerLeft, rect.centerRight, [
          accent.withValues(alpha: edgeBase),
          accent.withValues(alpha: edgeBase * 0.78),
          accent.withValues(alpha: 0.04),
        ], _fadeStops),
    );

    // 上边：设计稿实测从 0.54α 只衰减到 0.38α，是一条**近恒定**的亮线。
    // 原来 [1.0, 0.96, 0.60] 到右端只剩 0.19α，名牌右半截的描边直接
    // 消失，看起来像一条断掉的括号。
    if (topEdgeAlpha > 0) {
      canvas.drawLine(
        ui.Offset(cornerRadius, 0.75),
        ui.Offset(width - cornerRadius, 0.75),
        ui.Paint()
          ..strokeWidth = 1.5
          ..shader = ui.Gradient.linear(
            rect.centerLeft,
            rect.centerRight,
            [
              accent.withValues(alpha: topEdgeAlpha),
              accent.withValues(alpha: topEdgeAlpha * 0.92),
              accent.withValues(alpha: topEdgeAlpha * 0.76),
            ],
            const [0.0, 0.58, 1.0],
          ),
      );
    }

    // 左缘实心竖条：满高、贴边，左两角跟着牌面收圆。
    final barRect = ui.Rect.fromLTWH(0, 0, barWidth, height);
    canvas.save();
    canvas.clipRRect(
      ui.RRect.fromRectAndCorners(
        barRect,
        topLeft: ui.Radius.circular(cornerRadius),
        bottomLeft: ui.Radius.circular(cornerRadius),
      ),
    );
    canvas.drawRect(
      barRect,
      ui.Paint()..color = accent.withValues(alpha: edgeBoost),
    );
    canvas.restore();

    _paintText(canvas);
  }

  /// 文字**居中**：设计稿 `588:67` 文本块 132 宽，在 190 宽的牌里左右各留
  /// 29 / 25 —— 实际是居中排的（我方 `588:68` 同理：122 / 34·34）。
  ///
  /// 早期实现左对齐到竖条右侧 6px，文字整体比设计稿左移了约 20px。
  void _paintText(ui.Canvas canvas) {
    final painter =
        ui.ParagraphBuilder(
            ui.ParagraphStyle(
              fontSize: fontSize,
              fontWeight: ui.FontWeight.w600,
              fontFamily: 'monospace',
              textAlign: ui.TextAlign.center,
              maxLines: 1,
            ),
          )
          // 字距属于 TextStyle 而不是 ParagraphStyle（后者没有这个命名参数）。
          ..pushStyle(ui.TextStyle(color: accent, letterSpacing: 0.05))
          ..addText(label);
    final paragraph = painter.build()
      ..layout(ui.ParagraphConstraints(width: width));
    canvas.drawParagraph(
      paragraph,
      ui.Offset(0, (height - paragraph.height) / 2),
    );
  }
}
