import 'dart:async';

import 'package:biz/replay/duel_recording.dart';
import 'package:biz/replay/duel_recording_store.dart';
import 'package:biz/replay/replay_duel_service.dart';
import 'package:biz/replay/replay_playback.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../duel_room_page.dart';
import '../theme/duel_theme.dart';

/// 离线回放页：用一份本地录像驱动 r1 的场地/结算视图。
class ReplayPage extends StatefulWidget {
  const ReplayPage({super.key, required this.recording});

  final DuelRecording recording;

  @override
  State<ReplayPage> createState() => _ReplayPageState();
}

class _ReplayPageState extends State<ReplayPage> {
  late ReplayPlayback _playback;
  late ReplayDuelService _service;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _playback = ReplayPlayback(widget.recording);
    _service = ReplayDuelService(_playback);
  }

  void _restart() {
    final oldPlayback = _playback;
    final oldService = _service;
    oldPlayback.dispose();
    unawaited(oldService.disconnect());
    setState(() {
      _playback = ReplayPlayback(widget.recording);
      _service = ReplayDuelService(_playback);
      _generation++;
    });
  }

  @override
  void dispose() {
    _playback.dispose();
    unawaited(_service.disconnect());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DuelRoomPage(
    key: ValueKey('replay-page-$_generation'),
    args: const <String, Object?>{},
    replayPlayback: _playback,
    replayService: _service,
    onRestartReplay: _restart,
  );
}

/// 录像工具：本地录像列表，可播放、删除。
class ReplayListPage extends ConsumerStatefulWidget {
  const ReplayListPage({super.key});

  @override
  ConsumerState<ReplayListPage> createState() => _ReplayListPageState();
}

class _ReplayListPageState extends ConsumerState<ReplayListPage> {
  late Future<List<DuelRecording>> _recordings;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _recordings = ref.read(duelRecordingStoreProvider).list();
  }

  Future<void> _refresh() async {
    setState(_reload);
    await _recordings;
  }

  Future<void> _delete(DuelRecording recording) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除录像'),
        content: Text('确认删除「${recording.title}」？删除后无法恢复。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(duelRecordingStoreProvider).delete(recording.id);
    if (mounted) setState(_reload);
  }

  void _play(DuelRecording recording) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ReplayPage(recording: recording)),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: DuelTheme.background,
    appBar: AppBar(
      backgroundColor: DuelTheme.background,
      foregroundColor: DuelTheme.textPrimary,
      title: const Text('录像回放'),
      actions: [
        IconButton(
          key: const ValueKey('replays-refresh'),
          tooltip: '刷新',
          onPressed: _refresh,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
    ),
    body: FutureBuilder<List<DuelRecording>>(
      future: _recordings,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done &&
            !snapshot.hasData) {
          return const Center(
            child: CircularProgressIndicator(color: DuelTheme.accent),
          );
        }
        final recordings = snapshot.data ?? const <DuelRecording>[];
        if (recordings.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.video_library_outlined,
                    size: 48,
                    color: DuelTheme.textMuted,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '暂无录像',
                    style: TextStyle(
                      color: DuelTheme.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '完成一场决斗后会自动保存在这里',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: DuelTheme.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return RefreshIndicator(
          color: DuelTheme.accent,
          backgroundColor: DuelTheme.panel,
          onRefresh: _refresh,
          child: ListView.separated(
            key: const ValueKey('replays-list'),
            padding: const EdgeInsets.all(16),
            itemCount: recordings.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final recording = recordings[index];
              return _ReplayTile(
                key: ValueKey('replay-item-${recording.id}'),
                recording: recording,
                onPlay: () => _play(recording),
                onDelete: () => _delete(recording),
              );
            },
          ),
        );
      },
    ),
  );
}

class _ReplayTile extends StatelessWidget {
  const _ReplayTile({
    super.key,
    required this.recording,
    required this.onPlay,
    required this.onDelete,
  });

  final DuelRecording recording;
  final VoidCallback onPlay;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final result = recording.resultLabel;
    final resultColor = result == '胜利'
        ? DuelTheme.gold
        : result == '失败'
        ? DuelTheme.danger
        : result == '未完成'
        ? DuelTheme.warning
        : DuelTheme.textSecondary;
    final created = recording.createdAt;
    final time =
        '${created.year}-${created.month.toString().padLeft(2, '0')}-${created.day.toString().padLeft(2, '0')} '
        '${created.hour.toString().padLeft(2, '0')}:${created.minute.toString().padLeft(2, '0')}';
    final duration = _formatReplayDuration(recording.durationMs);
    return Material(
      color: DuelTheme.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: DuelTheme.panelBorder),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onPlay,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: DuelTheme.panelHigh,
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.play_arrow_rounded, color: DuelTheme.accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      recording.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: DuelTheme.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$result · ${recording.turnCount} 回合 · $duration · $time',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: DuelTheme.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: resultColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: resultColor.withValues(alpha: 0.5)),
                ),
                child: Text(
                  result,
                  style: TextStyle(
                    color: resultColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                key: ValueKey('replay-delete-${recording.id}'),
                tooltip: '删除录像',
                onPressed: onDelete,
                icon: Icon(
                  Icons.delete_outline_rounded,
                  color: DuelTheme.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _formatReplayDuration(int ms) {
  final totalSeconds = (ms / 1000).floor().clamp(0, 359999);
  final minutes = (totalSeconds ~/ 60).toString().padLeft(2, '0');
  final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
  return '$minutes:$seconds';
}
