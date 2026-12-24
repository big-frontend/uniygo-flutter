import 'package:flutter/material.dart';
import 'package:flutter/widget_previews.dart';
import 'package:duel_room1/duel_room_layout.dart';
import 'package:duel_room1/theme/duel_theme.dart';

/// 先后攻提示：居中短暂展示一次，自带淡入 → 停留 → 淡出 → [onDismiss] 的生命周期。
///
/// 调用方负责挂载/定位（通常包一层 `Positioned.fill` + `IgnorePointer` + `Center`），
/// 在 [onDismiss] 回调里把本组件从树中移除即可。
class TurnOrderHint extends StatefulWidget {
  final bool isFirst;

  /// 淡出完成时回调，调用方据此卸载本组件。
  final VoidCallback? onDismiss;

  const TurnOrderHint({super.key, required this.isFirst, this.onDismiss});

  @override
  State<TurnOrderHint> createState() => _TurnOrderHintState();
}

class _TurnOrderHintState extends State<TurnOrderHint> {
  static const _fadeDuration = Duration(milliseconds: 500);
  static const _holdDuration = Duration(milliseconds: 3200);

  double _opacity = 0.0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _opacity = 1.0);
    });
    Future.delayed(_holdDuration, () {
      if (!mounted) return;
      setState(() => _opacity = 0.0);
      Future.delayed(_fadeDuration, () {
        if (!mounted) return;
        widget.onDismiss?.call();
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final isFirst = widget.isFirst;
    final accent = isFirst ? DuelTheme.aqua : DuelTheme.rose;
    final s = DuelRoomLayout.of(context).uiScale;
    return AnimatedOpacity(
      opacity: _opacity,
      duration: _fadeDuration,
      curve: Curves.easeOutCubic,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 32 * s, vertical: 20 * s),
        decoration: BoxDecoration(
          color: DuelTheme.background.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(9 * s),
          border: Border.all(color: accent.withValues(alpha: 0.85), width: 1.5),
          boxShadow: [
            BoxShadow(
              color: accent.withValues(alpha: 0.28),
              blurRadius: 24 * s,
              spreadRadius: 2 * s,
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isFirst ? Icons.flash_on : Icons.shield,
              color: accent,
              size: 36 * s,
            ),
            SizedBox(height: 10 * s),
            Text(
              isFirst ? '你先攻' : '你后攻',
              style: TextStyle(
                color: accent,
                fontSize: 26 * s,
                fontWeight: FontWeight.w800,
                letterSpacing: 2 * s,
              ),
            ),
            SizedBox(height: 6 * s),
            Text(
              isFirst ? 'First Turn' : 'Second Turn',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.5),
                fontSize: 12 * s,
                letterSpacing: 1.5 * s,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

void _noop() {}

@Preview(name: 'TurnOrderHint — 先攻', size: Size(320, 220))
Widget turnOrderHintFirstPreview() =>
    const TurnOrderHint(isFirst: true, onDismiss: _noop);

@Preview(name: 'TurnOrderHint — 后攻', size: Size(320, 220))
Widget turnOrderHintSecondPreview() =>
    const TurnOrderHint(isFirst: false, onDismiss: _noop);
