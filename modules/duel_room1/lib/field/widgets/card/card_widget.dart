import 'package:biz/widgets/card_image.dart';
import 'package:flutter/material.dart';
import 'package:duel_room1/duel_room_layout.dart';
import 'package:duel_room1/theme/duel_theme.dart';

import '../../util/card_back_art.dart';

/// 2D 卡片控件：只管卡片长什么样，状态一律由外部判断后传入。
///
/// 职责与 Flame 侧的 [CardComponent]（field/components/card/card_component.dart）
/// 一一对应：
/// 1. 图片渲染（明牌画卡图、里侧画卡背）；
/// 2. 可选中/已选中态 → 整卡描边高亮（也支持外部指定描边色）；
/// 3. 左上角连锁序列 CL 角标；
/// 4. 右上角红色提醒点（可发动 / 需响应）；
/// 5. 右下角数量角标（牌堆剩余 / 超量素材数）。
///
/// 为什么要在 widgets 层再抽一个：这些装饰原先在区域浏览器、确认浮卡、
/// 确认卡列表、宣言选卡、指示物分配、表示形式选择等地方各写了一遍，
/// 宽高 / 圆角 / 描边色各不相同，改一处对不齐一处。抽出来之后卡长什么样
/// 只有一个答案，各处只传尺寸与状态（卡名、来源徽标等外壳仍由调用方负责）。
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
    this.showCodeFallback = true,
    this.onTap,
  });

  /// 卡号；[faceDown] 为 true 时不加载卡图（里侧卡不该泄露内容）。
  final int code;

  final double width;

  /// 默认按真卡比例 59:86 算高。
  final double? height;

  /// 里侧：画卡背。
  final bool faceDown;

  /// 可选中：整卡描边（比 [selected] 弱一档）。
  final bool selectable;

  /// 已选中：亮青描边 + 外发光。
  final bool selected;

  /// 外部指定的描边色（如可发动的金色脉冲）；优先级高于 [selectable]/[selected]。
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

  /// 卡图未就绪时是否回退显示卡号（选卡网格里常关掉，避免噪声）。
  final bool showCodeFallback;

  final VoidCallback? onTap;

  static const _cyan = DuelTheme.accent;
  static const _gold = DuelTheme.gold;

  @override
  Widget build(BuildContext context) {
    final w = width;
    final h = height ?? width * 86 / 59;
    final ring =
        borderColor ??
        (selected
            ? _cyan
            : selectable
            ? _cyan.withValues(alpha: 0.55)
            : null);

    final content = Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: faceDown
                ? CardBackface(radius: radius)
                : CardImage(
                    code: code,
                    width: w,
                    height: h,
                    fit: fit,
                    showCodeFallback: showCodeFallback,
                  ),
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
                            color: _cyan.withValues(alpha: 0.55),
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
              background: _gold,
              foreground: Colors.black,
            ),
          ),
        if (alert) Positioned(right: 3, top: 3, child: const CardAlertDot()),
        if (count != null)
          Positioned(
            right: 2,
            bottom: 2,
            child: CardBadge(
              text: count! > 99 ? '99+' : '$count',
              background: const Color(0xE60A1421),
              foreground: _cyan,
              bordered: true,
            ),
          ),
      ],
    );

    return SizedBox(
      width: w,
      height: h,
      child: onTap == null
          ? content
          : GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: content,
            ),
    );
  }
}

/// 卡背：与 Flame 侧卡背共用同一画法（[CardBackArt]），保证两套渲染
/// 出来的里侧卡是同一张图。
class CardBackface extends StatelessWidget {
  const CardBackface({super.key, this.radius = 4});

  final double radius;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _CardBackPainter(radius), size: Size.infinite);
  }
}

class _CardBackPainter extends CustomPainter {
  const _CardBackPainter(this.radius);

  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    CardBackArt.paint(
      canvas,
      RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
    );
  }

  @override
  bool shouldRepaint(covariant _CardBackPainter oldDelegate) =>
      oldDelegate.radius != radius;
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
    final s = DuelRoomLayout.of(context).uiScale;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 3 * s, vertical: 1 * s),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(3 * s),
        border: bordered
            ? Border.all(color: DuelTheme.accent.withValues(alpha: 0.6))
            : null,
      ),
      child: Text(
        text,
        style: TextStyle(
          color: foreground,
          fontSize: s < 1 ? 8.0 : 8 * s,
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
    final s = DuelRoomLayout.of(context).uiScale;
    final resolvedSize = size * s;
    return Container(
      width: resolvedSize,
      height: resolvedSize,
      decoration: BoxDecoration(
        color: DuelTheme.danger,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: DuelTheme.danger.withValues(alpha: 0.8),
            blurRadius: 5,
          ),
        ],
      ),
    );
  }
}
