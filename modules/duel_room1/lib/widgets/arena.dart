import 'package:flutter/material.dart';

import '../theme/celestial_art.dart';
import '../theme/duel_theme.dart';

/// The illustrated sky stays still while the new stage settles in.
class Arena extends StatelessWidget {
  const Arena({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const RepaintBoundary(child: CustomPaint(painter: SkyPainter())),
        SafeArea(
          child: Center(
            child: TweenAnimationBuilder<double>(
              tween: Tween(
                begin: MediaQuery.disableAnimationsOf(context) ? 1.0 : 0.0,
                end: 1,
              ),
              duration: const Duration(milliseconds: 360),
              curve: Curves.easeOutCubic,
              builder: (_, t, body) => Transform.translate(
                offset: Offset(0, (1 - t) * 16),
                child: Opacity(opacity: t, child: body),
              ),
              child: child,
            ),
          ),
        ),
      ],
    );
  }
}

class ArenaHeading extends StatelessWidget {
  const ArenaHeading(
    this.title,
    this.caption, {
    super.key,
    this.color = DuelTheme.gold,
    this.size = 36,
  });
  final String title, caption;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _filigree(false),
          Flexible(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                caption,
                style: DuelTheme.caption.copyWith(color: color),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          _filigree(true),
        ],
      ),
      const SizedBox(height: 8),
      Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: DuelTheme.display.copyWith(
          fontSize: size,
          letterSpacing: 4,
          shadows: [Shadow(color: color.withAlpha(95), blurRadius: 22)],
        ),
      ),
    ],
  );
  Widget _filigree(bool reverse) => Transform.flip(
    flipX: reverse,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 42,
          height: 1,
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [color.withAlpha(0), color]),
          ),
        ),
        Transform.rotate(
          angle: .7854,
          child: Container(width: 6, height: 6, color: color),
        ),
      ],
    ),
  );
}

class ArenaPanel extends StatelessWidget {
  const ArenaPanel({
    super.key,
    required this.child,
    this.color = DuelTheme.panelBorder,
    this.padding = const EdgeInsets.all(22),
  });
  final Widget child;
  final Color color;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: color),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xF2112639), Color(0xF7081422)],
      ),
      boxShadow: const [
        BoxShadow(
          color: Color(0x66000000),
          blurRadius: 24,
          offset: Offset(0, 10),
        ),
      ],
    ),
    child: child,
  );
}

class ArenaSection extends StatelessWidget {
  const ArenaSection(this.icon, this.title, {super.key, this.trailing});
  final IconData icon;
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 20, color: DuelTheme.gold),
      const SizedBox(width: 9),
      Text(
        title,
        style: const TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: DuelTheme.ivory,
          letterSpacing: 1,
        ),
      ),
      const SizedBox(width: 12),
      if (trailing == null)
        const Expanded(child: Divider(color: DuelTheme.panelBorder))
      else
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              return Row(
                children: [
                  const Expanded(child: Divider(color: DuelTheme.panelBorder)),
                  const SizedBox(width: 10),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: (box.maxWidth - 10).clamp(0, 230),
                    ),
                    child: trailing,
                  ),
                ],
              );
            },
          ),
        ),
    ],
  );
}

/// 主操作使用亮金色，次操作保留深色底。
class ArenaAction extends StatelessWidget {
  const ArenaAction({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.primary = true,
  });
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final lit = primary && onPressed != null;
    final ink = lit ? const Color(0xFF2A1C0B) : DuelTheme.textBody;
    return Material(
      borderRadius: BorderRadius.circular(8),
      color: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: lit
                ? const [Color(0xFFFFE8B6), Color(0xFFE2AD5E)]
                : const [DuelTheme.panelHigh, DuelTheme.panel],
          ),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: lit ? DuelTheme.ivory : DuelTheme.panelBorder,
          ),
        ),
        child: TextButton(
          onPressed: onPressed,
          style: TextButton.styleFrom(
            foregroundColor: ink,
            disabledForegroundColor: DuelTheme.textMuted,
            minimumSize: const Size(0, 50),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 19),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    letterSpacing: 1,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
