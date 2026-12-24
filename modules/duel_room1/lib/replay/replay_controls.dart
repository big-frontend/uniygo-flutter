import 'package:flutter/material.dart';
import 'package:biz/replay/replay_playback.dart';
import 'package:duel_room1/theme/duel_theme.dart';

/// 回放悬浮控制条：播放/暂停、单步、倍速、重播与进度。
class ReplayControlsBar extends StatelessWidget {
  const ReplayControlsBar({
    super.key,
    required this.playback,
    this.onRestart,
    this.onClose,
    this.leading,
  });

  final ReplayPlayback playback;
  final VoidCallback? onRestart;
  final VoidCallback? onClose;
  final Widget? leading;

  String _speedLabel(double speed) {
    if ((speed - speed.roundToDouble()).abs() < 0.01) {
      return '${speed.round()}x';
    }
    return '${speed.toStringAsFixed(1)}x';
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: playback,
    builder: (context, _) {
      final finished = playback.isFinished;
      return Material(
        color: DuelTheme.panelGlass,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: DuelTheme.panelBorder),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 4)],
              _ReplayIconButton(
                key: const ValueKey('replay-toggle'),
                tooltip: finished
                    ? (onRestart == null ? '已结束' : '重新播放')
                    : playback.isPlaying
                    ? '暂停'
                    : '继续',
                icon: finished
                    ? (onRestart == null
                          ? Icons.stop_rounded
                          : Icons.replay_rounded)
                    : playback.isPlaying
                    ? Icons.pause_rounded
                    : Icons.play_arrow_rounded,
                onTap: () {
                  if (finished) {
                    onRestart?.call();
                  } else {
                    playback.togglePlay();
                  }
                },
              ),
              _ReplayIconButton(
                key: const ValueKey('replay-step'),
                tooltip: '单步',
                icon: Icons.skip_next_rounded,
                onTap: finished ? null : playback.stepForward,
              ),
              const SizedBox(width: 4),
              SizedBox(
                width: 92,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${playback.currentIndex}/${playback.total}  ·  ${_formatDuration(playback.positionMs)}',
                      style: TextStyle(
                        color: DuelTheme.textSecondary,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: LinearProgressIndicator(
                        value: playback.progress.clamp(0.0, 1.0),
                        minHeight: 3,
                        backgroundColor: DuelTheme.panelBorder,
                        valueColor: AlwaysStoppedAnimation(DuelTheme.accent),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              _ReplayTextButton(
                key: const ValueKey('replay-speed'),
                label: _speedLabel(playback.speed),
                onTap: playback.cycleSpeed,
              ),
              _ReplayTextButton(
                key: const ValueKey('replay-restart'),
                label: '重播',
                onTap: onRestart,
              ),
              if (onClose != null)
                _ReplayIconButton(
                  key: const ValueKey('replay-close'),
                  tooltip: '退出回放',
                  icon: Icons.close_rounded,
                  onTap: onClose,
                ),
            ],
          ),
        ),
      );
    },
  );
}

String _formatDuration(int ms) {
  final totalSeconds = (ms / 1000).floor().clamp(0, 359999);
  final minutes = (totalSeconds ~/ 60).toString().padLeft(2, '0');
  final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
  return '$minutes:$seconds';
}

class _ReplayIconButton extends StatelessWidget {
  const _ReplayIconButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        width: 32,
        height: 32,
        child: Icon(
          icon,
          size: 20,
          color: onTap == null
              ? DuelTheme.textMuted.withValues(alpha: 0.4)
              : DuelTheme.accent,
        ),
      ),
    ),
  );
}

class _ReplayTextButton extends StatelessWidget {
  const _ReplayTextButton({
    super.key,
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(12),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Text(
        label,
        style: TextStyle(
          color: onTap == null ? DuelTheme.textMuted : DuelTheme.accent,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}
