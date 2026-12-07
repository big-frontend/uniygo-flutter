/// 场地底板的绘制辅助（纯 Dart，不依赖组件树）。
///
/// 卡槽自己的填充/边框/短码在 slot/slot_component.dart，
/// 两边共用的霓虹柔光工具在 util/glow_paint.dart。
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import '../../../theme/cyber_palette.dart';
import '../../models/field_layout.dart';
import '../../util/glow_paint.dart';

/// 行分隔双线之间的间距（贴图 px）。
const double zoneRowBandGap = 16;

// ───────────────────────── 场地底板烘焙 ─────────────────────────

Future<ui.Image> paintZoneField({int width = 1400, int height = 1000}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  final w = width.toDouble();
  final h = height.toDouble();

  // 暗角：中心提亮、四角压暗（F00 实测 (19,46,75) → (8,25,39)）。
  // 半径取到四角；卡位贴片用同一套系数（见 SlotComponent）。
  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, w, h),
    ui.Paint()
      ..shader = ui.Gradient.radial(
        ui.Offset(w / 2, h / 2),
        math.sqrt(w * w + h * h) / 2,
        [CyberPalette.fieldFloor, CyberPalette.fieldFloorEdge],
      ),
  );

  // 竖向分隔线（7 列世界等宽）。设计稿 F00 实测：列缝处 (14,43,63) vs
  // 槽内 (12,37,60)——只是一道几乎看不见的青色余晖。之前按 F14 示意线
  // 的 0.42α 画（实机 (21,118,142)），整块场地因此呈「格子布」感，
  // 与设计稿的平涂观感差很远，这里压到 0.03α。
  final gridPaint = ui.Paint()
    ..color = CyberPalette.fieldLine.withValues(alpha: 0.03)
    ..strokeWidth = 1.6;
  for (var i = 1; i < Field3DLayout.cols; i++) {
    final x = w * i / Field3DLayout.cols;
    canvas.drawLine(ui.Offset(x, 0), ui.Offset(x, h), gridPaint);
  }

  // 行色带：设计稿在每个行边界画**两条**线——上一条是上一行的收边色
  // （y=191 品红 (139,55,122)），下一条是下一行的起边色（y=201 紫
  // (105,78,192)），间距约 9 个设计 px。列缝处（无卡位描边的 x）同样
  // 能看到这两条，说明它们是贯穿整块场地的行分隔，不是卡位边框。
  // 只画一条会让 5 行糊成一整块，设计稿的分行感就丢了。
  //
  // 线宽：贴图 1400px 对应场地 1520 物理像素（≈1.09 倍），设计稿的行
  // 分隔线是 1 个设计像素（≈1.2 物理像素）的亚像素线，所以这里取
  // 1.2 贴图像素而不是 2.0——2.0 会光栅化成 2 个物理像素的实心亮线。
  void band(double y, ui.Color color) {
    bloomLine(canvas, ui.Offset(0, y), ui.Offset(w, y), color: color);
    canvas.drawLine(
      ui.Offset(0, y),
      ui.Offset(w, y),
      ui.Paint()
        ..strokeWidth = 1.2
        ..color = color,
    );
  }

  for (var row = 1; row < Field3DLayout.rows; row++) {
    final y = h * row / Field3DLayout.rows;
    band(y, _rowAccent(row - 1));
    band(y + zoneRowBandGap, _rowAccent(row));
  }
  // 上下外沿各取本行色（内缩 5px，让外框的青色轮廓线单独露出来）。
  band(5, _rowAccent(0));
  band(h - 5, _rowAccent(Field3DLayout.rows - 1));

  // 外框：设计稿不是一圈等亮的边框，而是「前亮后暗」的渐隐轮廓——
  // 左右两条边从底部 0.68α 渐隐到顶部 0.15α（实测 y=500 (28,162,191)、
  // y=350 (21,86,112)、y=200 (15,59,82) 的同一条线），上下两条边是暗
  // 一档的常亮线（顶部 (17,72,96) / 底部 (17,68,91)）。
  // 之前按 0.28α 画成等亮矩形，整块场地像一张桌垫。
  final sidePaint = ui.Paint()
    ..strokeWidth = 2.0
    ..shader = ui.Gradient.linear(ui.Offset(0, h), ui.Offset(0, 0), [
      CyberPalette.fieldLine.withValues(alpha: 0.68),
      CyberPalette.fieldLine.withValues(alpha: 0.15),
    ]);
  // 左右立边的柔光：同一段渐变压掉一档 alpha，宽度×3.2 由 _bloomLine 给。
  final sideGlow = ui.Gradient.linear(ui.Offset(0, h), ui.Offset(0, 0), [
    CyberPalette.fieldLine.withValues(alpha: 0.20),
    CyberPalette.fieldLine.withValues(alpha: 0.04),
  ]);
  bloomLine(
    canvas,
    ui.Offset(1, 0),
    ui.Offset(1, h),
    color: CyberPalette.fieldLine,
    width: 2.0,
    shader: sideGlow,
  );
  bloomLine(
    canvas,
    ui.Offset(w - 1, 0),
    ui.Offset(w - 1, h),
    color: CyberPalette.fieldLine,
    width: 2.0,
    shader: sideGlow,
  );
  canvas.drawLine(ui.Offset(1, 0), ui.Offset(1, h), sidePaint);
  canvas.drawLine(ui.Offset(w - 1, 0), ui.Offset(w - 1, h), sidePaint);

  final edgePaint = ui.Paint()
    ..strokeWidth = 2.0
    ..color = CyberPalette.fieldLine.withValues(alpha: 0.24);
  bloomLine(
    canvas,
    ui.Offset(0, 1),
    ui.Offset(w, 1),
    color: CyberPalette.fieldLine,
    width: 2.0,
    alpha: 0.12,
  );
  canvas.drawLine(ui.Offset(0, 1), ui.Offset(w, 1), edgePaint);
  edgePaint.color = CyberPalette.fieldLine.withValues(alpha: 0.30);
  bloomLine(
    canvas,
    ui.Offset(0, h - 1),
    ui.Offset(w, h - 1),
    color: CyberPalette.fieldLine,
    width: 2.0,
    alpha: 0.14,
  );
  canvas.drawLine(ui.Offset(0, h - 1), ui.Offset(w, h - 1), edgePaint);

  return recorder.endRecording().toImage(width, height);
}

ui.Color _rowAccent(int row) => switch (row) {
  0 => CyberPalette.fieldRowOppSt,
  1 => CyberPalette.fieldRowOppM,
  2 => CyberPalette.fieldRowEmz,
  3 => CyberPalette.fieldRowSelfM,
  _ => CyberPalette.fieldRowSelfSt,
};
