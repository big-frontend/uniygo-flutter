import 'package:flutter/material.dart';
import 'package:qr_code/qr_code.dart';

/// 二维码展示视图（纯 UI，编码能力来自 qr_code 基础包）。
class QrCodeView extends StatelessWidget {
  const QrCodeView({
    super.key,
    required this.data,
    this.size = 150,
    this.padding = const EdgeInsets.all(10),
    this.backgroundColor = Colors.white,
    this.foregroundColor = const Color(0xFF05070F),
    this.encoder = const DefaultQrCodeEncoder(),
  });

  final String data;
  final double size;
  final EdgeInsets padding;
  final Color backgroundColor;
  final Color foregroundColor;
  final QrCodeEncoder encoder;

  @override
  Widget build(BuildContext context) {
    final matrix = encoder.encode(data);
    return SizedBox(
      width: size,
      height: size,
      child: ColoredBox(
        color: backgroundColor,
        child: Padding(
          padding: padding,
          child: CustomPaint(
            painter: _QrCodePainter(matrix: matrix, color: foregroundColor),
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
  }
}

class _QrCodePainter extends CustomPainter {
  const _QrCodePainter({required this.matrix, required this.color});

  final QrCodeMatrix matrix;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final cell = size.shortestSide / matrix.moduleCount;
    final paint = Paint()..color = color;
    for (var row = 0; row < matrix.moduleCount; row++) {
      for (var col = 0; col < matrix.moduleCount; col++) {
        if (!matrix.isDark(row, col)) continue;
        canvas.drawRect(
          Rect.fromLTWH(col * cell, row * cell, cell, cell),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _QrCodePainter oldDelegate) =>
      oldDelegate.matrix != matrix || oldDelegate.color != color;
}
