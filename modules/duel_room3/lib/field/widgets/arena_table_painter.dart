import 'package:flutter/material.dart';

import '../components/zone/zone_paint.dart';
import '../models/field_layout.dart';
import '../models/table_projection.dart';

/// 入场演出的桌面。外部相机只负责投影这张静态画布。
class ArenaTablePainter extends CustomPainter {
  const ArenaTablePainter();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(0, 200);
    canvas.save();
    canvas.translate(800, 600);
    canvas.scale(Field3DLayout.cellW, Field3DLayout.cellD);
    canvas.translate(-800, -600);
    final edge = ArenaArt.cut(const Rect.fromLTRB(68, 92, 1532, 1144), 36);
    canvas.drawShadow(edge, Colors.black, 32, true);
    canvas.drawPath(edge, Paint()..color = const Color(0xff12233c));
    canvas.drawPath(
      edge,
      Paint()
        ..color = ArenaArt.ice
        ..strokeWidth = 3
        ..style = PaintingStyle.stroke,
    );
    ArenaArt.chassis(canvas, const Size(1600, 1200));
    canvas.translate(100, 100);
    ArenaArt.floor(canvas, const Size(1400, 1000));
    canvas.restore();
    canvas.translate(100,100);
    for (final slot in Field3DLayout.buildSlots(0)) {
      final footprint = Field3DLayout.slotFootprint(slot);
      final size = Size(footprint.x, footprint.y) * TableProjection.unit;
      canvas.save();
      canvas.translate(
        700 + slot.center.x * TableProjection.unit - size.width / 2,
        500 + slot.center.z * TableProjection.unit - size.height / 2,
      );
      ArenaArt.socket(canvas, size, slot);
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(ArenaTablePainter oldDelegate) => false;
}
