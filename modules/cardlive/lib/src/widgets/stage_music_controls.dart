import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'stage_audio.dart';

class StageMusicControls extends StatelessWidget {
  const StageMusicControls({super.key, required this.audio});
  final StageAudio audio;
  Future<void> _choose(BuildContext context) async {
    try {
      final file = await openFile(
        acceptedTypeGroups: [
          const XTypeGroup(
            label: '音乐',
            extensions: ['mp3', 'wav', 'm4a', 'ogg'],
            uniformTypeIdentifiers: ['public.audio'],
          ),
        ],
      );
      if (file == null) return;
      final mime = file.name.toLowerCase().endsWith('.wav')
          ? 'audio/wav'
          : file.name.toLowerCase().endsWith('.ogg')
          ? 'audio/ogg'
          : file.name.toLowerCase().endsWith('.m4a')
          ? 'audio/mp4'
          : 'audio/mpeg';
      await audio.loadMusic(await file.readAsBytes(), file.name, mime);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('无法打开音乐文件，请重试')));
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: audio,
    builder: (context, _) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: audio.muted ? '开启会场声音' : '静音会场',
          onPressed: audio.toggleMute,
          icon: Icon(
            audio.muted ? Icons.volume_off : Icons.volume_up,
            size: 20,
          ),
        ),
        PopupMenuButton<String>(
          tooltip: audio.error ?? '背景音乐：${audio.title}',
          icon: const Icon(Icons.music_note, size: 20),
          onSelected: (choice) async {
            if (choice == 'preview') {
              await audio.playPreview();
            } else if (choice == 'local') {
              await _choose(context);
            } else {
              await launchUrl(
                Uri.parse(stagePreviewTrackUrl),
                mode: LaunchMode.externalApplication,
              );
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem(
              enabled: false,
              child: Text(audio.error ?? audio.title),
            ),
            const PopupMenuItem(
              value: 'preview',
              child: Text('播放《熱き決闘者たち》· 30 秒试听'),
            ),
            const PopupMenuItem(value: 'local', child: Text('选择本地音乐 · 循环播放')),
            const PopupMenuItem(
              value: 'official',
              child: Text('打开原曲完整版 · Apple Music'),
            ),
          ],
        ),
      ],
    ),
  );
}
