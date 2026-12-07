import 'dart:ui' as ui;

import '../../../theme/cyber_palette.dart';
import 'package:duelink/duelink.dart' show DuelPhase;
import 'phase_rail_geometry.dart';

/// 阶段导轨的贴图烘焙（**平铺版**：正矩形 + 等分行高）。
///
/// 面板已经世界锚定、和场地共面，透视由相机提供，所以贴图里不再画设计稿
/// 那个「上窄下宽的梯形 + 厚度 + 底部投影」——那套是给贴屏面板模拟透视用
/// 的，平铺后会显得整块歪掉、和场地不平行。
///
/// 布局：7 个等分行（表头 + 6 个阶段），左缘一条亮青竖条、右缘一条暗竖条，
/// 当前阶段整行提亮成一条高亮带（位置由外部逐帧插值传入，不按行取整）。
class PhaseRailPainter {
  PhaseRailPainter({required this.turn, required this.phase});

  int turn;
  DuelPhase phase;

  /// 高亮带上下边（设计 px）。
  double bandTop = PhaseRailGeometry.bounds[0];
  double bandBottom = PhaseRailGeometry.bounds[1];

  /// 面板在贴图里的实际宽 / 高（设计 px）。
  ///
  /// 导轨要做成细长条：宽比设计稿实例盒窄、高保持 470，行高不变，只有
  /// 文字可用宽度变窄——所以这里按实际宽度排版，而不是把 360 宽的画布
  /// 横向压扁（压扁会把字拉变形）。
  double panelW = PhaseRailGeometry.boxW;
  double panelH = PhaseRailGeometry.boxH;

  // ── 设计稿实测色 ──────────────────────────────────────────────
  static const ui.Color _headColor = ui.Color(0xFF22E6FF);
  static const ui.Color _passedCode = ui.Color(0xFF5C7C91);
  static const ui.Color _passedLabel = ui.Color(0xFF3C5566);
  static const ui.Color _futureCode = ui.Color(0xFF44627B);
  static const ui.Color _futureLabel = ui.Color(0xFF3A5164);
  static const ui.Color _activeCode = ui.Color(0xFFBFF9E6);
  static const ui.Color _activeLabel = ui.Color(0xFF22E6FF);
  static const ui.Color _faceColor = ui.Color(0xFF07171C);
  static const ui.Color _bandColor = ui.Color(0xFF0A2B3A);
  static const ui.Color _leftEdge = ui.Color(0xFF16889C);
  static const ui.Color _rightEdge = ui.Color(0xFF04101A);
  static const ui.Color _outline = ui.Color(0xFF0C3B4B);
  static const ui.Color _dividerHead = ui.Color(0xFF0B3343);
  static const ui.Color _divider = ui.Color(0xFF0E2C3C);

  /// 把整块面板画到 [canvas]（画布尺寸 = 设计 px 的实例盒）。
  void paint(ui.Canvas canvas) {
    final w = panelW;
    final h = panelH;
    final rect = ui.Rect.fromLTWH(0, 0, w, h);

    canvas.save();

    // 底色。
    canvas.drawRect(rect, ui.Paint()..color = _faceColor);

    // 当前阶段高亮带。
    canvas.drawRect(
      ui.Rect.fromLTWH(0, bandTop, w, bandBottom - bandTop),
      ui.Paint()..color = _bandColor,
    );

    // 行分隔线（等分，表头那条略亮）。
    final rowH = h / PhaseRailGeometry.rowCount;
    for (var i = 0; i <= PhaseRailGeometry.rowCount; i++) {
      final y = rowH * i;
      canvas.drawLine(
        ui.Offset(0, y),
        ui.Offset(w, y),
        ui.Paint()
          ..strokeWidth = 1
          ..color = i == 0 ? _dividerHead : _divider,
      );
    }

    // 左缘受光带（当前阶段那段提亮到主强调色）。
    canvas.drawRect(
      ui.Rect.fromLTWH(0, 0, 3, h),
      ui.Paint()..color = _leftEdge,
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(0, bandTop, 3, bandBottom - bandTop),
      ui.Paint()..color = CyberPalette.cyan,
    );

    // 右缘背光带（厚度感）。
    canvas.drawRect(
      ui.Rect.fromLTWH(w - 3, 0, 3, h),
      ui.Paint()..color = _rightEdge,
    );

    // 外描边。
    canvas.drawRect(
      rect.deflate(0.5),
      ui.Paint()
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = _outline,
    );

    _paintText(canvas);
    canvas.restore();
  }

  // ───────────────────────── 文字 ─────────────────────────

  void _paintText(ui.Canvas canvas) {
    final w = panelW;
    final rowH = panelH / PhaseRailGeometry.rowCount;

    // 表头：TURN 01。
    _text(
      canvas,
      "TURN ${turn.toString().padLeft(2, '0')}",
      center: ui.Offset(w / 2, rowH / 2),
      width: w,
      fontSize: 12,
      color: _headColor,
      weight: ui.FontWeight.w600,
      letterSpacing: 1.2,
    );

    // 6 个阶段：代号 + 中文，两行一起在本行竖直居中。
    final phases = PhaseRailGeometry.phases;
    final activeIndex = PhaseRailGeometry.indexOf(phase);
    for (var i = 0; i < phases.length; i++) {
      final active = i == activeIndex;
      final passed = i < activeIndex;
      final centerY = rowH * (i + 1) + rowH / 2;

      final code = _paragraph(
        _phaseCode(phases[i]),
        width: w,
        fontSize: 13,
        color: active ? _activeCode : (passed ? _passedCode : _futureCode),
        weight: ui.FontWeight.w600,
        letterSpacing: 1,
      );
      final label = _paragraph(
        _phaseLabel(phases[i]),
        width: w,
        fontSize: 9.5,
        color: active ? _activeLabel : (passed ? _passedLabel : _futureLabel),
        weight: ui.FontWeight.w400,
      );
      final total = code.height + 2 + label.height;
      final top = centerY - total / 2;
      canvas.drawParagraph(code, ui.Offset(0, top));
      canvas.drawParagraph(label, ui.Offset(0, top + code.height + 2));
    }
  }

  ui.Paragraph _paragraph(
    String text, {
    required double width,
    required double fontSize,
    required ui.Color color,
    required ui.FontWeight weight,
    double letterSpacing = 0,
  }) {
    final builder =
        ui.ParagraphBuilder(
            ui.ParagraphStyle(
              textAlign: ui.TextAlign.center,
              fontSize: fontSize,
              fontWeight: weight,
              fontFamily: 'monospace',
              maxLines: 1,
            ),
          )
          ..pushStyle(
            ui.TextStyle(
              color: color,
              letterSpacing: letterSpacing,
              fontSize: fontSize,
            ),
          )
          ..addText(text);
    return builder.build()..layout(ui.ParagraphConstraints(width: width));
  }

  void _text(
    ui.Canvas canvas,
    String text, {
    required ui.Offset center,
    required double width,
    required double fontSize,
    required ui.Color color,
    required ui.FontWeight weight,
    double letterSpacing = 0,
  }) {
    final p = _paragraph(
      text,
      width: width,
      fontSize: fontSize,
      color: color,
      weight: weight,
      letterSpacing: letterSpacing,
    );
    canvas.drawParagraph(p, ui.Offset(0, center.dy - p.height / 2));
  }
}

/// 阶段代号（导轨主字）。
String _phaseCode(DuelPhase phase) => switch (phase) {
  DuelPhase.sp => 'SP',
  DuelPhase.m1 => 'M1',
  DuelPhase.bp => 'BP',
  DuelPhase.m2 => 'M2',
  DuelPhase.ep => 'EP',
  _ => 'DP',
};

/// 阶段中文副标。
String _phaseLabel(DuelPhase phase) => switch (phase) {
  DuelPhase.sp => '准备',
  DuelPhase.m1 => '主要1',
  DuelPhase.bp => '战斗',
  DuelPhase.m2 => '主要2',
  DuelPhase.ep => '结束',
  _ => '抽卡',
};
