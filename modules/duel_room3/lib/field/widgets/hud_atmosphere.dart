import 'package:flutter/material.dart';

// ───────────────────────────── 氛围层 ─────────────────────────────

/// 设计稿的底色**不是一块纯色**：左上角有品红辉光、右上角有青蓝辉光、
/// 顶部还有一层横向蓝雾（远端的场地被它整体提亮一档）。
///
/// 3D 场景只能给一张均匀的暗色地纹（实测屏上 (10,22,38)），这层光晕
/// 补在它之上、所有 HUD 元素之下。三块都是软渐变，所以不会盖住卡面细节。
class HudAtmosphere extends StatelessWidget {
  const HudAtmosphere({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox.expand(
    child: CustomPaint(painter: HudAtmospherePainter(), isComplex: true),
  );
}

class HudAtmospherePainter extends CustomPainter {
  const HudAtmospherePainter();

  /// 顶部蓝雾的横向剖面（设计稿 y=6 逐点实测反解出的 alpha）：
  /// x=400 → 0.10，x=600 → 0.20，x=800 → 0.28（峰），x=1200 → 0.20。
  /// 它是个**平顶团雾**，两端收得比较陡，单条线性或径向都拟合不出来。
  static const List<Color> _washColors = [
    Color(0x1A3C5FAF), // 0.00  x=0
    Color(0x1A3C5FAF), // 0.25  x=400
    Color(0x403C5FAF), // 0.38  x=608
    Color(0x523C5FAF), // 0.50  x=800
    Color(0x473C5FAF), // 0.63  x=1008
    Color(0x3F3C5FAF), // 0.69  x=1104
    Color(0x333C5FAF), // 0.75  x=1200
    Color(0x0D3C5FAF), // 1.00  x=1600
  ];
  static const List<double> _washStops = [
    0.0,
    0.25,
    0.38,
    0.50,
    0.63,
    0.69,
    0.75,
    1.0,
  ];

  /// 纵向淡出：满强度到 y≈270，y≈432 归零（再往下是场地本身的亮度）。
  static const List<Color> _washFadeColors = [
    Color(0xFFFFFFFF),
    Color(0xFFFFFFFF),
    Color(0x00FFFFFF),
    Color(0x00FFFFFF),
  ];
  static const List<double> _washFadeStops = [0.0, 0.30, 0.48, 1.0];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final box = Offset.zero & size;

    // ── 顶部蓝雾 ──
    // 横向剖面 × 纵向淡出：用 saveLayer 让纵向渐变以 dstIn 裁掉横向渐变的
    // alpha，等价于两层相乘。直接叠两层只会相互叠加，做不出「平顶 + 收边」。
    final horiz = const LinearGradient(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
      colors: _washColors,
      stops: _washStops,
    ).createShader(box);
    final vert = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: _washFadeColors,
      stops: _washFadeStops,
    ).createShader(box);
    canvas.saveLayer(box, Paint());
    canvas.drawRect(box, Paint()..shader = horiz);
    canvas.drawRect(
      box,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = vert,
    );
    canvas.restore();

    // ── 左上品红辉光 ──
    // 设计稿角落 (53,27,59)，x=100 处红通道仍剩 81%、x=200 剩 46%、
    // x=300 只剩 9% —— 衰减比线性陡，所以用 4 档色标而不是 2 档。
    // 颜色刻意偏红少蓝：早期用 (110,35,95) 时角落蓝通道冲到 81。
    canvas.drawRect(
      box,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-1.06, -1.02),
          radius: 0.55,
          colors: [
            Color(0x6B781F52),
            Color(0x56781F52),
            Color(0x30781F52),
            Color(0x03781F52),
            Color(0x00781F52),
          ],
          stops: [0.0, 0.25, 0.50, 0.75, 1.0],
        ).createShader(box),
    );

    // ── 右上青蓝辉光 ──
    // 设计稿 x=1500 最亮 (24,63,100)、x=1592 (26,55,89)：**峰在角落内侧**，
    // 到最右反而回落一档，所以是一枚贴在右上角的小光斑（半径 ~360），
    // 半径放大到 0.68 时 y=300 的右边线会被整条提亮，实测偏亮 11。
    canvas.drawRect(
      box,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(0.875, -1.05),
          radius: 0.34,
          colors: [Color(0x6C3280C6), Color(0x363280C6), Color(0x003280C6)],
          stops: [0.0, 0.45, 1.0],
        ).createShader(box),
    );
  }

  @override
  bool shouldRepaint(covariant HudAtmospherePainter oldDelegate) => false;
}
