import 'dart:math' as math;

import 'package:biz/widgets/card_image.dart';
import 'package:flutter/material.dart';

import '../deck_theme.dart';

/// 卡面保持实卡比例，只有扇形封面跟随可用空间缩放。
class DeckTile extends StatelessWidget {
  const DeckTile({
    super.key,
    required this.name,
    required this.codes,
    required this.onTap,
    required this.subtitle,
    this.badge,
    this.action,
  });

  final String name;
  final List<int> codes;
  final VoidCallback onTap;
  final Widget subtitle;
  final Widget? badge;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    const ink = DeckCenterTheme.cyan;
    return Material(
      color: DeckCenterTheme.panel,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(9),
        side: const BorderSide(color: DeckCenterTheme.border),
      ),
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ClipRect(
                  child: CustomPaint(
                    painter: const _Orbit(ink),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.contain,
                        child: _Fan(codes: codes, ink: ink),
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DeckCenterTheme.textStyle(
                        15,
                        weight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 5),
                    DefaultTextStyle(
                      style: DeckCenterTheme.textStyle(
                        12,
                        color: DeckCenterTheme.muted,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      child: subtitle,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (badge != null)
            Positioned(
              left: 8,
              top: 8,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: DeckCenterTheme.background.withValues(alpha: .86),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 4,
                  ),
                  child: badge!,
                ),
              ),
            ),
          Positioned.fill(
            child: Material(
              color: Colors.transparent,
              child: Semantics(
                label: name,
                button: true,
                child: InkWell(
                  onTap: onTap,
                  hoverColor: ink.withValues(alpha: .09),
                ),
              ),
            ),
          ),
          if (action != null) Positioned(right: 2, top: 2, child: action!),
        ],
      ),
    );
  }
}

class _Fan extends StatelessWidget {
  const _Fan({required this.codes, required this.ink});
  final List<int> codes;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    final count = codes.isEmpty ? 3 : math.min(4, codes.length);
    Widget card(int index) {
      final step = index.isOdd ? (index + 1) ~/ 2 : -index ~/ 2;
      final offset = step - (count.isEven ? .5 : 0);
      return Positioned(
        top: 15 + offset.abs() * 9,
        left: 66 + offset * 37,
        child: Transform.rotate(
          angle: offset * .22,
          child: Container(
            width: 68,
            height: 99,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black54,
                  blurRadius: 10,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: codes.isNotEmpty
                ? CardImage(code: codes[index], width: 68, height: 99)
                : Container(
                    key: index == 0
                        ? const Key('deck-cover-placeholder')
                        : null,
                    padding: const EdgeInsets.all(4),
                    decoration: DeckCenterTheme.panelDecoration(
                      stroke: ink,
                      radius: 5,
                    ),
                    child: DecoratedBox(
                      decoration: DeckCenterTheme.panelDecoration(
                        color: Color.alphaBlend(
                          ink.withValues(alpha: .13),
                          DeckCenterTheme.panel,
                        ),
                        stroke: ink.withValues(alpha: .5),
                        radius: 2,
                      ),
                      child: Icon(Icons.auto_awesome, size: 28, color: ink),
                    ),
                  ),
          ),
        ),
      );
    }

    return SizedBox(
      width: 200,
      height: 132,
      child: Stack(
        clipBehavior: Clip.none,
        children: [for (var i = count - 1; i >= 0; i--) card(i)],
      ),
    );
  }
}

/// 封面底纹由同心圆、刻度与星轨组成，不依赖网络图片。
class _Orbit extends CustomPainter {
  const _Orbit(this.ink);
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, .4),
          radius: 1.45,
          colors: [ink.withValues(alpha: .23), ink.withValues(alpha: .03)],
        ).createShader(rect),
    );
    canvas.translate(size.width / 2, size.height * .65);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8
      ..color = ink.withValues(alpha: .16);
    final r = size.height * .64;
    for (final radius in [.8, 1.0, 1.06, 1.38]) {
      canvas.drawCircle(Offset.zero, radius * r, line);
    }
    for (var i = 0; i < 64; i++) {
      canvas.drawLine(
        Offset(r, 0),
        Offset(r * (i % 4 == 0 ? 1.13 : 1.04), 0),
        line,
      );
      if (i % 8 == 0) canvas.drawCircle(Offset(r * 1.38, 0), 2, line);
      canvas.rotate(math.pi / 32);
    }
  }

  @override
  bool shouldRepaint(_Orbit oldDelegate) => oldDelegate.ink != ink;
}
