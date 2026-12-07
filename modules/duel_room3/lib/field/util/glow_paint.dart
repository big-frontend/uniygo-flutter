import 'dart:ui' as ui;

/// 霓虹线的柔光底衬（加色混合 + 窄高斯）。
///
/// 设计稿的场地线几乎是锐利的：强青线峰值 414，正下方 1px 就掉到
/// 176，再下一像素已经回到背景 132-140——只有一档抗锯齿的衰减，
/// 没有那种外扩的光晕。
///
/// 所以这里只补「设计稿有、实机没有」的那一档：贴图直接光栅化出来的
/// 线是硬边，补一个 sigma≈1px 的窄晕，正好等效于设计稿的抗锯齿。
/// 运行时零开销，不需要后处理 pass。
/// 霓虹线的柔光底衬（加色混合 + 窄高斯）。
///
/// 设计稿的场地线**几乎是锐利的**：强青线峰值 414，正下方 1px 就掉到
/// 176，再下一像素已经回到背景 132-140——只有**一档抗锯齿**的衰减，
/// 没有那种外扩的光晕（早期把相邻的暗线误读成了 halo，按 sigma 2.4
/// 加了一圈，实测衰减宽度直接翻倍，比设计稿还软）。
///
/// 所以这里只补「设计稿有、实机没有」的那一档：贴图直接光栅化出来的
/// 线是硬边（峰值旁边就是背景），补一个 sigma≈1px 的窄晕，正好等效于
/// 设计稿的抗锯齿。运行时零开销，不需要后处理 pass。
void bloomLine(
  ui.Canvas canvas,
  ui.Offset a,
  ui.Offset b, {
  required ui.Color color,
  double width = 1.2,
  double sigma = 1.05,
  double alpha = 0.32,
  ui.Shader? shader,
}) {
  final paint = ui.Paint()
    ..strokeWidth = width * 2.2
    ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, sigma)
    ..blendMode = ui.BlendMode.plus;
  if (shader != null) {
    paint.shader = shader;
  } else {
    paint.color = color.withValues(alpha: alpha);
  }
  canvas.drawLine(a, b, paint);
}

/// 边框色：怪兽/魔陷按阵营取行色，EMZ 酸绿；侧区按**用途**取色
/// （见 [CyberPalette.fieldSideDeck] 注释：F00 实测敌我同色）。
