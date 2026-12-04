import 'dart:math' as math;

import 'package:flutter/material.dart';

// ───────────────────────── 顶部卡背扇形 ─────────────────────────

/// 对方手牌卡背扇形（设计稿 `597:4462`「C/HandFan/Back 实例」）。
///
/// 实例盒 286×108 落在画布 (657,0)，五张卡**尺寸完全一致**，只是绕
/// 自身中心旋转 —— 之前把旋转后的 AABB 当卡面尺寸，才读成「外圈卡更大」。
///
/// 用 `W = w·cosθ + h·sinθ` 反解五张卡的 AABB（92×104.8 / 82.8×98.2 /
/// 72×90），解出来全是 **72×90**：
///
/// | 卡 | 旋转 | 卡心 x（相对盒） | 卡心 y |
/// |----|------|-----------------|--------|
/// | 1  | -15° | 50.6            | 52.6   |
/// | 2  | -7.5°| 96.8            | 55.8   |
/// | 3  | 0°   | 143             | 57     |
/// | 4  | +7.5°| 189.2           | 55.8   |
/// | 5  | +15° | 235.4           | 52.6   |
///
/// 三条规律：卡心**等距 46.2**、夹角**步进 7.5°**（总张角 30°）、
/// 卡心随 |k|² **上浮** 4.4（扇面是「凸向上」的拱，和己方手牌相反）。
///
/// 卡面是四层结构（全部实测自 vector 节点）：
/// - 外框：填充 `#0D2231`、描边 `#22E6FF`
/// - 内框：描边 `#2E7A96`，宽向内缩 6.6%、高向内缩 11.3%
/// - 中心菱形：描边 `#22E6FF`，**绝对尺寸固定 ≈19.5**（不随卡缩放）
/// - 顶部横线：`#22E6FF` @0.75
class HudCardFan extends StatelessWidget {
  const HudCardFan({super.key, required this.s, required this.count});

  final double s;

  /// 对方手牌张数。设计稿按 5 张给，其他张数沿用同一套间距/夹角。
  final int count;

  /// 实例盒（设计稿实测 286×108，落在画布 x 657..943、y 0..108）。
  static const double boxW = 286;
  static const double boxH = 108;

  /// 卡面尺寸（五张一致）。
  static const double cardW = 72;
  static const double cardH = 90;

  /// 相邻卡心水平间距。
  static const double _gap = 46.2;

  /// 相邻卡夹角（度），5 张 → 总张角 30°。
  static const double _stepAngle = 7.5;

  /// 中心卡的卡心 y（外圈随 k² 上浮 [arcRise]）。
  static const double _centerY = 57;
  static const double arcRise = 4.4;

  @override
  Widget build(BuildContext context) {
    final n = count <= 0 ? 1 : count;
    final half = (n - 1) / 2;
    return SizedBox(
      width: boxW * s,
      height: boxH * s,
      child: Stack(
        clipBehavior: Clip.none,
        // 由外圈往里画：中心的卡压在相邻卡之上（设计稿里中心卡描边完整）。
        // 己方手牌正好相反——那边外圈卡心更低、离镜头更近，所以在最上层。
        children: [for (final i in _outerToInner(n)) _cardAt(i, half)],
      ),
    );
  }

  /// 按 |k| 降序（外圈 → 中心）给出绘制顺序。
  static List<int> _outerToInner(int n) {
    final half = (n - 1) / 2;
    return List<int>.generate(n, (i) => i)
      ..sort((a, b) => (b - half).abs().compareTo((a - half).abs()));
  }

  Widget _cardAt(int i, double half) {
    // k ∈ [-1, 1]：0 = 正中，±1 = 最外侧。
    final k = half == 0 ? 0.0 : (i - half) / half;
    final cx = boxW / 2 + (i - half) * _gap;
    final cy = _centerY - arcRise * k * k;
    return Positioned(
      left: (cx - cardW / 2) * s,
      top: (cy - cardH / 2) * s,
      width: cardW * s,
      height: cardH * s,
      child: Transform.rotate(
        // 正角 = 顺时针：左侧 k<0 → 逆时针（卡顶朝中间倾）。
        angle: _stepAngle * k * math.pi / 180,
        child: CustomPaint(painter: _CardBackPainter(s: s)),
      ),
    );
  }
}

/// 单张卡背：外框 + 内框 + 中心菱形 + 顶部横线。
class _CardBackPainter extends CustomPainter {
  const _CardBackPainter({required this.s});

  /// 设计 px → 逻辑 px。
  final double s;

  static const Color _edge = Color(0xFF22E6FF);
  static const Color _inner = Color(0xFF2E7A96);
  static const Color _body = Color(0xFF0D2231);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    // 手机上 s≈0.42，1 设计 px 的描边只有 0.42 逻辑 px，会被抗锯齿打散成
    // 虚线；留 0.9 的下限保住「实线」的观感。
    final hair = math.max(0.9, 1 * s);
    final hairInner = math.max(0.8, 0.9 * s);
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(1.5 * s),
    );

    canvas.drawRRect(rrect, Paint()..color = _body);
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = hair
        ..color = _edge,
    );

    // 内框：设计稿宽内缩 6.6%、高内缩 11.3%（不是等比）。
    final insetW = w * 0.0665;
    final insetH = h * 0.113;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(insetW, insetH, w - insetW * 2, h - insetH * 2),
        Radius.circular(0.8 * s),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = hairInner
        ..color = _inner,
    );

    // 菱形：绝对尺寸固定（中心卡与外卡实测都是 19.5~20），不随卡缩放。
    final d = 19.5 * s;
    final cx = w / 2;
    final cy = h * 0.455;
    canvas.drawPath(
      Path()
        ..moveTo(cx, cy - d / 2)
        ..lineTo(cx + d / 2, cy)
        ..lineTo(cx, cy + d / 2)
        ..lineTo(cx - d / 2, cy)
        ..close(),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = hair
        ..color = _edge,
    );
    final dot = 6.8 * s;
    canvas.drawRect(
      Rect.fromCenter(center: Offset(cx, cy), width: dot, height: dot),
      Paint()..color = _edge.withValues(alpha: 0.95),
    );

    // 顶部横线：距卡顶 3.4，左右各内缩 19%。
    canvas.drawLine(
      Offset(w * 0.19, 3.4 * s),
      Offset(w * 0.81, 3.4 * s),
      Paint()
        ..strokeWidth = hair
        ..color = _edge.withValues(alpha: 0.75),
    );
  }

  @override
  bool shouldRepaint(covariant _CardBackPainter old) => old.s != s;
}

/// 线框卡：外框 + 内发丝线 + 可选顶部色带（己方手牌的卡面占位）。
class HudCardShell extends StatelessWidget {
  const HudCardShell({
    super.key,
    required this.s,
    required this.width,
    required this.height,
    required this.color,
    required this.filled,
    this.bandColor,
    this.bodyColor,
    this.glyphColor,
    this.showDiamond = true,
  });

  final double s;
  final double width;
  final double height;
  final Color color;
  final bool filled;
  final Color? bandColor;
  final Color? bodyColor;
  final Color? glyphColor;
  final bool showDiamond;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width * s,
      height: height * s,
      decoration: BoxDecoration(
        color:
            bodyColor ??
            (filled
                ? const Color(0xFF123049).withValues(alpha: 0.9)
                : const Color(0xFF1C294C).withValues(alpha: 0.42)),
        border: Border.all(
          color: color,
          // 手牌盒在手机上 s≈0.42，1.6 设计 px 只剩 0.67 逻辑 px，
          // 会被抗锯齿打成虚线；留 1.0 的下限保住实线观感。
          width: (1.6 * s).clamp(1.0, 3.2),
        ),
        borderRadius: BorderRadius.circular(3 * s),
      ),
      child: Stack(
        children: [
          if (bandColor != null)
            Positioned(
              left: 6 * s,
              right: 6 * s,
              top: 9 * s,
              height: height * 0.362 * s,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: bandColor,
                  borderRadius: BorderRadius.circular(2 * s),
                ),
              ),
            ),
          Positioned(
            left: 5 * s,
            right: 5 * s,
            top: 5 * s,
            bottom: 5 * s,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(
                  color: const Color(0xFF1A4B6D).withValues(alpha: 0.35),
                  width: 1.2 * s,
                ),
                borderRadius: BorderRadius.circular(2 * s),
              ),
            ),
          ),
          if (showDiamond)
            Align(
              alignment: const Alignment(0, -0.10),
              child: HudDiamond(
                s: s,
                size: width * 0.22 * s,
                color: glyphColor ?? color,
              ),
            ),
        ],
      ),
    );
  }
}

class HudDiamond extends StatelessWidget {
  const HudDiamond({
    super.key,
    required this.s,
    required this.size,
    required this.color,
  });

  final double s;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: 0.7853981634,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          border: Border.all(color: color, width: 1 * s),
        ),
        child: Center(
          child: Container(
            width: size * 0.26,
            height: size * 0.26,
            color: color,
          ),
        ),
      ),
    );
  }
}
