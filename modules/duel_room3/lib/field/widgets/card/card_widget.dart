import 'package:biz/duel/states/duel_chain_state.dart';
import 'package:duel_room3/field/components/card/astral_sleeve.dart';
import 'package:biz/widgets/card_image.dart';
import 'package:flutter/material.dart';
import '../../components/card/marker_painter.dart';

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
    this.chainInset = 0,
    this.chainOnRight = false,
    this.chainFailure,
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
  final double chainInset;
  final bool chainOnRight;
  final ChainFailure? chainFailure;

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
            if (chainFailure != null)
              Positioned.fill(
                child: IgnorePointer(
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey(chainFailure),
                    tween: Tween(begin: 1.45, end: 1),
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutBack,
                    builder: (_, scale, child) =>
                        Transform.scale(scale: scale, child: child),
                    child: ColoredBox(
                      color: const Color(0x66000000),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.block,
                              color: chainFailure == ChainFailure.negated
                                  ? const Color(0xFFFF3B5C)
                                  : const Color(0xFFFFB84D),
                              size: _w * .44,
                            ),
                            Text(
                              chainFailure == ChainFailure.negated
                                  ? '发动无效'
                                  : '效果无效',
                              style: TextStyle(
                                fontSize: _w * .17,
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (chainSequence != null)
              Positioned(
                left: chainOnRight ? null : 2,
                right: chainOnRight ? 2 : null,
                top: chainInset + 2,
                child: CustomPaint(
                  size: const Size.square(16),
                  painter: MarkerPainter.chain(
                    chainSequence,
                    negated: chainFailure != null,
                  ),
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

/// 与三维组件共用卡背画稿，永远不访问隐藏卡的卡图。
class CardBackface extends StatelessWidget {
  const CardBackface({super.key, this.radius = 4});
  final double radius;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: const CustomPaint(painter: AstralSleeve(), size: Size.infinite),
  );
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
  const CardAlertDot({super.key, this.size = 11});

  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: const MarkerPainter.alert(),
    );
  }
}
