import '../theme/celestial_art.dart';
import '../theme/duel_theme.dart';
import 'arena.dart';
import 'package:flutter/material.dart';

class InteractionIsolation extends StatelessWidget {
  const InteractionIsolation({
    super.key,
    required this.active,
    required this.child,
    this.excludeSemantics = false,
  });

  final bool active;
  final bool excludeSemantics;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      excluding: !active && excludeSemantics,
      child: ExcludeFocus(
        excluding: !active,
        child: IgnorePointer(ignoring: !active, child: child),
      ),
    );
  }
}

/// Shared by both pre-duel choices. The room notifier owns the actual timeout.
class StageSelectionPanelHost extends StatelessWidget {
  const StageSelectionPanelHost({
    super.key,
    required this.title,
    required this.caption,
    required this.child,
    required this.status,
    this.seconds,
  });
  final String title, caption, status;
  final int? seconds;
  final Widget child;

  @override
  Widget build(BuildContext context) => Arena(
    child: ConstrainedBox(
      key: const ValueKey('stage-selection-panel-constraints'),
      constraints: const BoxConstraints(maxWidth: 750),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 38),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ArenaHeading(title, caption),
            const SizedBox(height: 32),
            child,
            const SizedBox(height: 26),
            if (seconds != null)
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 1.0, end: 0.0),
                duration: Duration(seconds: seconds!),
                builder: (context, t, _) => SizedBox(
                  width: 252,
                  child: Column(
                    children: [
                      Text(
                        t <= 0 ? '等待确认…' : '${(t * seconds!).ceil()} 秒后自动选择',
                        style: TextStyle(
                          fontSize: 14,
                          color: t < .3 ? DuelTheme.rose : DuelTheme.textBody,
                        ),
                      ),
                      const SizedBox(height: 10),
                      LinearProgressIndicator(
                        value: t,
                        minHeight: 3,
                        backgroundColor: DuelTheme.panelBorder,
                        color: t < .3 ? DuelTheme.rose : DuelTheme.gold,
                      ),
                    ],
                  ),
                ),
              )
            else
              Semantics(
                liveRegion: true,
                child: Text(
                  status,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 17,
                    color: DuelTheme.textBody,
                    fontWeight: FontWeight.w600,
                    height: 1.6,
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// A single selectable card. Results reuse the same face without the button.
class DuelChoice extends StatefulWidget {
  const DuelChoice({
    super.key,
    required this.label,
    required this.icon,
    required this.tone,
    this.onTap,
    this.selected = false,
    this.revealed = false,
    this.hint,
  });
  final String label;
  final IconData icon;
  final Color tone;
  final VoidCallback? onTap;
  final bool selected, revealed;
  final String? hint;
  @override
  State<DuelChoice> createState() => _DuelChoiceState();
}

class _DuelChoiceState extends State<DuelChoice> {
  bool _hover = false, _focus = false;

  @override
  Widget build(BuildContext context) {
    final tone = widget.tone;
    final enabled = widget.onTap != null;
    final active = widget.selected || (enabled && (_hover || _focus));
    return LayoutBuilder(
      builder: (context, box) {
        final compact = box.maxWidth < 146;
        final d = box.maxWidth.clamp(64.0, 190.0) * .77;
        final contents = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(height: compact ? 18 : 28),
            CustomPaint(
              painter: _Seal(tone),
              child: SizedBox.square(
                dimension: d,
                child: Center(
                  child: Icon(
                    widget.icon,
                    size: d * .42,
                    color: tone,
                    shadows: [
                      Shadow(color: tone.withAlpha(127), blurRadius: 20),
                    ],
                  ),
                ),
              ),
            ),
            SizedBox(height: compact ? 12 : 20),
            Text(
              widget.label,
              style: DuelTheme.display.copyWith(fontSize: compact ? 18 : 26),
            ),
            const SizedBox(height: 8),
            if (widget.hint != null)
              Text(
                widget.hint!,
                style: const TextStyle(
                  color: DuelTheme.textSecondary,
                  fontSize: 14,
                ),
                textAlign: TextAlign.center,
              )
            else
              Icon(
                widget.selected ? Icons.check_circle : Icons.diamond_outlined,
                size: 16,
                color: tone,
              ),
            SizedBox(height: compact ? 18 : 28),
          ],
        );
        return AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          transform: Matrix4.translationValues(0, active ? -7 : 0, 0),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color.alphaBlend(
                  tone.withAlpha(active ? 96 : 48),
                  DuelTheme.panel,
                ),
                DuelTheme.background,
              ],
            ),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: active
                  ? DuelTheme.ivory
                  : tone.withAlpha(enabled || widget.revealed ? 158 : 65),
            ),
            boxShadow: active
                ? [BoxShadow(color: tone.withAlpha(70), blurRadius: 30)]
                : [],
          ),
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: Material(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
                side: BorderSide(color: tone.withAlpha(64)),
              ),
              type: MaterialType.transparency,
              child: widget.revealed
                  ? contents
                  : Semantics(
                      selected: widget.selected,
                      button: true,
                      enabled: enabled,
                      child: InkWell(
                        onTap: widget.onTap,
                        canRequestFocus: enabled,
                        onHover: (v) => setState(() => _hover = v),
                        onFocusChange: (v) => setState(() => _focus = v),
                        borderRadius: BorderRadius.circular(8),
                        child: Opacity(
                          opacity: enabled || widget.selected ? 1 : .48,
                          child: contents,
                        ),
                      ),
                    ),
            ),
          ),
        );
      },
    );
  }
}

class _Seal extends CustomPainter {
  const _Seal(this.color);
  final Color color;
  @override
  void paint(Canvas c, Size size) {
    final p = size.center(Offset.zero), r = size.width * .49;
    CelestialArt.dial(c, p, r, color.withAlpha(94));
    c.drawCircle(p, r * .655, Paint()..color = DuelTheme.panel);
    for (final d in [Offset(r * .92, 0), Offset(0, r * .92)]) {
      final brush = Paint()..color = color;
      CelestialArt.star(c, p + d, r * .087, brush);
      CelestialArt.star(c, p - d, r * .087, brush);
    }
  }

  @override
  bool shouldRepaint(_Seal oldDelegate) => color != oldDelegate.color;
}
