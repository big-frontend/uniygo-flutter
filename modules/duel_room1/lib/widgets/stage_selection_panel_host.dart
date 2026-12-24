import '../duel_room_layout.dart';
import '../theme/celestial_art.dart';
import '../theme/duel_theme.dart';
import 'arena.dart';
import 'package:flutter/material.dart';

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
  Widget build(BuildContext context) {
    return Arena(
      child: DuelRoomViewport(
        child: Builder(
          builder: (context) {
            final spec = DuelRoomLayout.of(context);
            final s = spec.stageBodyScale;
            return ConstrainedBox(
              key: const ValueKey('stage-selection-panel-constraints'),
              constraints: BoxConstraints(maxWidth: 860 * spec.stageScale),
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: 18 * s,
                  vertical: spec.viewport.height < 540
                      ? 8
                      : 44 * spec.stageScale,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ArenaHeading(title, caption, size: spec.stageTitleSize),
                    SizedBox(height: spec.viewport.height < 540 ? 10 : 32 * s),
                    child,
                    SizedBox(height: spec.viewport.height < 540 ? 10 : 26 * s),
                    if (seconds != null)
                      TweenAnimationBuilder<double>(
                        tween: Tween(begin: 1.0, end: 0.0),
                        duration: Duration(seconds: seconds!),
                        builder: (context, t, _) => SizedBox(
                          width: 252 * s,
                          child: Column(
                            children: [
                              Text(
                                t <= 0
                                    ? '等待确认…'
                                    : '${(t * seconds!).ceil()} 秒后自动选择',
                                style: TextStyle(
                                  fontSize: 14 * s,
                                  color: t < .3
                                      ? DuelTheme.rose
                                      : DuelTheme.textBody,
                                ),
                              ),
                              SizedBox(height: 10 * s),
                              LinearProgressIndicator(
                                value: t,
                                minHeight: 3 * s,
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
                          style: TextStyle(
                            fontSize: 17 * s,
                            color: DuelTheme.textBody,
                            fontWeight: FontWeight.w600,
                            height: 1.6,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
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
        final spec = DuelRoomLayout.of(context);
        final s = spec.stageBodyScale;
        final compact = box.maxWidth < 146 * s;
        final limit = 190.0 * spec.stageScale;
        final d = (box.maxWidth * .77).clamp(0.0, limit);
        final contents = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(height: compact ? 18 * spec.stageScale : 28 * s),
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
            SizedBox(height: compact ? 12 * spec.stageScale : 20 * s),
            Text(
              widget.label,
              style: DuelTheme.display.copyWith(
                fontSize: compact ? 18 * spec.stageScale : 26 * s,
              ),
            ),
            const SizedBox(height: 8),
            if (widget.hint != null)
              Text(
                widget.hint!,
                style: TextStyle(
                  color: DuelTheme.textSecondary,
                  fontSize: 14 * s,
                ),
                textAlign: TextAlign.center,
              )
            else
              Icon(
                widget.selected ? Icons.check_circle : Icons.diamond_outlined,
                size: 16 * s,
                color: tone,
              ),
            SizedBox(height: compact ? 18 * spec.stageScale : 28 * s),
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
