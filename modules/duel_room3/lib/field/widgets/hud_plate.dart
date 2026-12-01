import 'package:flutter/material.dart';

// ───────────────────────────── 名牌 ─────────────────────────────

/// 带描边的等宽字牌：左上（品红）与左下（青）各一个。
///
/// 设计稿的形状是「**直角面板 + 左缘 3px 实心竖条**」（`588:388` /
/// `588:390`），竖条与描边同色，但竖条是不透明的实心块——它是整块牌
/// 唯一的强对比，描边只是 0.9px 的细线。早期实现只有渐变描边、没有
/// 竖条，实机上名牌看上去像一圈发虚的框。
class HudPlate extends StatelessWidget {
  const HudPlate({
    super.key,
    required this.s,
    required this.width,
    required this.height,
    required this.color,
    required this.text,
    required this.fontSize,
  });

  final double s;
  final double width;
  final double height;
  final Color color;
  final String text;
  final double fontSize;

  /// 左缘竖条宽度（设计稿 `588:388` / `588:390` 都是 3px）。
  static const double _barWidth = 3;

  /// 受光侧竖边的提亮 alpha。两块牌**同一套受光**（都是左缘亮），
  /// 早期「我方名牌右上受光」的设定在新版设计稿里已经没有了。
  static const double _edgeBoost = 0.95;
  static const double _edgeBase = 0.26;
  static const double _topEdgeAlpha = 0.40;

  @override
  Widget build(BuildContext context) {
    // 设计稿是「左侧受光」的牌：左竖边最亮，上下边次之，右边几乎熄灭，
    // 底也是横向渐变（左紫右藏青）。用两层叠出来，而不是 uniform border。
    final r = BorderRadius.circular(8 * s);
    return SizedBox(
      width: width * s,
      height: height * s,
      child: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: r,
                gradient: LinearGradient(
                  colors: [
                    const Color(0xFF342345).withValues(alpha: 0.80),
                    const Color(0xFF172640).withValues(alpha: 0.72),
                  ],
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: CustomPaint(
              painter: HudEdgeFadePainter(
                // 设计稿名牌的角比图例更方一些（约 5）。
                radius: 5 * s,
                width: 1.5 * s,
                colors: [
                  color.withValues(alpha: _edgeBase),
                  color.withValues(alpha: _edgeBase * 0.78),
                  color.withValues(alpha: 0.04),
                ],
                leftBoost: _edgeBoost,
                topEdgeAlpha: _topEdgeAlpha,
              ),
            ),
          ),
          // 左缘实心竖条：满高、贴边，左两角跟着牌面收圆。
          // 选 [edgeBoost] 而不是满不透明——设计稿里竖条的实测色就是
          // 「描边色 × 0.95」压在底色上的结果（对方 (186,49,123)）。
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: _barWidth * s,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: color.withValues(alpha: _edgeBoost),
                borderRadius: BorderRadius.horizontal(
                  left: Radius.circular(8 * s),
                ),
              ),
            ),
          ),
          // 文字左对齐：设计稿 `588:67` 的起点 x=33（牌左 24 + 竖条 3 + 6）。
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: EdgeInsets.only(left: 9 * s, right: 6 * s),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  text,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: fontSize * s,
                    height: 1,
                    color: color,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.05 * s,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 横向渐隐的圆角描边（左亮右暗）。
class HudEdgeFadePainter extends CustomPainter {
  HudEdgeFadePainter({
    required this.radius,
    required this.width,
    required this.colors,
    this.leftBoost = 0.0,
    this.topEdgeAlpha = 0.0,
  });

  final double radius;
  final double width;
  final List<Color> colors;

  /// 描边的衰减剖面：受光边满亮 → 45% 处开始掉 → 背光边只剩 1/3。
  static const List<double> stops = [0.0, 0.45, 1.0];

  /// 受光侧竖边单独提亮到该 alpha。
  final double leftBoost;

  /// 上边单独补一条近恒定的亮线（设计稿上边几乎不随 x 衰减）。
  final double topEdgeAlpha;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(width / 2),
      Radius.circular(radius),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: colors,
          stops: stops,
        ).createShader(rect),
    );
    if (topEdgeAlpha > 0) {
      final c = colors.first;
      canvas.drawLine(
        Offset(radius, width / 2),
        Offset(size.width - radius, width / 2),
        Paint()
          ..strokeWidth = width
          ..shader = LinearGradient(
            // 设计稿实测：上边从 0.54α 只衰减到 0.38α（左 x=150 (108,40,91)、
            // 右 x=300 (81,41,83)），是一条**近恒定**的亮线。原来的
            // [1.0, 0.96, 0.60] 到右端只剩 0.19α，名牌右半截的描边直接
            // 消失，看起来像一条断掉的括号。
            colors: [
              c.withValues(alpha: topEdgeAlpha),
              c.withValues(alpha: topEdgeAlpha * 0.92),
              c.withValues(alpha: topEdgeAlpha * 0.76),
            ],
            stops: const [0.0, 0.58, 1.0],
          ).createShader(rect),
      );
    }
    if (leftBoost > 0) {
      // 沿圆角走一圈（只取左窄条），避免在矮面板上画成一块「亮斑」。
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, width * 6, size.height));
      canvas.drawRRect(
        rrect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..color = colors.first.withValues(alpha: leftBoost),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant HudEdgeFadePainter old) =>
      old.width != width ||
      old.colors != colors ||
      old.leftBoost != leftBoost ||
      old.topEdgeAlpha != topEdgeAlpha;
}
