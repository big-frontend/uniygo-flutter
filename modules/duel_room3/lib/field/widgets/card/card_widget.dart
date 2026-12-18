import 'package:biz/widgets/card_image.dart';
import 'package:flutter/material.dart';

import '../../../theme/hud_theme.dart';

/// 2D 卡片控件：只管卡片长什么样，状态一律由外部判断后传入。
///
/// 职责与 3D 的 CardComponent（field/components/card/card_component.dart）
/// 一一对应：
/// 1. 图片渲染（明牌画卡图、里侧画卡背）；
/// 2. 可选中：整卡描边；已选中：亮青描边 + 外发光；
/// 3. 左上角连锁序列 CL 角标；
/// 4. 右上角红色提醒点（可发动 / 需响应）；
/// 5. 右下角数量角标（牌堆剩余 / 超量素材数）。
///
/// 为什么要在 widgets 层再抽一个：这些装饰原先在区域浏览器、确认浮卡、
/// 确认卡列表、宣言选卡、指示物分配五个地方各写了一遍，宽高 / 圆角 / 描边色
/// 各不相同，改一处对不齐一处。抽出来之后卡长什么样只有一个答案，
/// 各处只传尺寸与状态。
class CardWidget extends StatelessWidget {
  const CardWidget({
    super.key,
    required this.code,
    this.width = 96,
    this.height,
    this.faceDown = false,
    this.selectable = false,
    this.selected = false,
    this.borderColor,
    this.borderWidth = 2,
    this.chainSequence,
    this.alert = false,
    this.count,
    this.radius = 6,
    this.fit = BoxFit.cover,
    this.onTap,
  });

  /// 卡号；faceDown 为 true 时不加载卡图（里侧卡不该泄露内容）。
  final int code;

  final double width;

  /// 默认按真卡比例 59:86 算高。
  final double? height;

  /// 里侧：画卡背。
  final bool faceDown;

  /// 可选中：整卡描边（比 selected 弱一档）。
  final bool selectable;

  /// 已选中：亮青描边 + 外发光。
  final bool selected;

  /// 外部指定的描边色（如可发动的金色脉冲）；优先级高于 selectable。
  final Color? borderColor;

  final double borderWidth;

  /// 左上角连锁序号（1 起），null 不显示。
  final int? chainSequence;

  /// 右上角红点提醒。
  final bool alert;

  /// 右下角数量（牌堆剩余 / 素材数），null 不显示。
  final int? count;

  final double radius;
  final BoxFit fit;
  final VoidCallback? onTap;

  /// 与 r1 CardWidget 对齐的选中亮青。
  static const _selectionCyan = Color(0xFF00F0FF);

  double get _w => width;

  double get _h => height ?? width * 86 / 59;

  @override
  Widget build(BuildContext context) {
    final ring =
        borderColor ??
        (selected
            ? _selectionCyan
            : selectable
            ? _selectionCyan.withValues(alpha: 0.55)
            : null);
    return SizedBox(
      width: _w,
      height: _h,
      child: GestureDetector(
        onTap: onTap,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(radius),
                child: faceDown
                    ? const CardBackface()
                    : CardImage(code: code, width: _w, height: _h, fit: fit),
              ),
            ),
            if (ring != null)
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(radius),
                      border: Border.all(color: ring, width: borderWidth),
                      boxShadow: selected
                          ? [
                              BoxShadow(
                                color: _selectionCyan.withValues(alpha: 0.55),
                                blurRadius: 8,
                              ),
                            ]
                          : null,
                    ),
                  ),
                ),
              ),
            if (chainSequence != null)
              Positioned(
                left: 2,
                top: 2,
                child: CardBadge(
                  text: 'CL$chainSequence',
                  background: const Color(0xFF22E6FF),
                  foreground: Colors.black,
                ),
              ),
            if (alert)
              Positioned(right: 3, top: 3, child: const CardAlertDot()),
            if (count != null)
              Positioned(
                right: 2,
                bottom: 2,
                child: CardBadge(
                  text: count! > 99 ? '99+' : count.toString(),
                  background: const Color(0xE60A1421),
                  foreground: HudTheme.cyan,
                  bordered: true,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 卡背：深蓝渐变 + 金色细描边 + 中心菱形，与 3D 侧 CardTextureCache 的
/// 卡背同一观感（2D 不必烘纹理，画出来即可）。
class CardBackface extends StatelessWidget {
  const CardBackface({super.key, this.radius = 4});

  final double radius;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1B2440), Color(0xFF0C1226)],
        ),
        border: Border.all(color: const Color(0x666B4E1E), width: 1.5),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Center(
        child: FractionallySizedBox(
          widthFactor: 0.5,
          heightFactor: 0.5,
          child: CustomPaint(painter: _DiamondPainter()),
        ),
      ),
    );
  }
}

class _DiamondPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width / 2, 0)
      ..lineTo(size.width, size.height / 2)
      ..lineTo(size.width / 2, size.height)
      ..lineTo(0, size.height / 2)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = const Color(0xFF8A6A2A),
    );
  }

  @override
  bool shouldRepaint(covariant _DiamondPainter oldDelegate) => false;
}

/// 卡角小角标（CL 序号 / 数量）。
class CardBadge extends StatelessWidget {
  const CardBadge({
    super.key,
    required this.text,
    required this.background,
    required this.foreground,
    this.bordered = false,
  });

  final String text;
  final Color background;
  final Color foreground;
  final bool bordered;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(3),
        border: bordered
            ? Border.all(color: HudTheme.cyan.withValues(alpha: 0.6))
            : null,
      ),
      child: Text(
        text,
        style: TextStyle(
          color: foreground,
          fontSize: 8,
          fontWeight: FontWeight.w900,
          height: 1.2,
        ),
      ),
    );
  }
}

/// 右上角红点提醒（可发动 / 需响应）。
class CardAlertDot extends StatelessWidget {
  const CardAlertDot({super.key, this.size = 8});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFFFF4B6E),
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFFF4B6E).withValues(alpha: 0.8),
            blurRadius: 5,
          ),
        ],
      ),
    );
  }
}
