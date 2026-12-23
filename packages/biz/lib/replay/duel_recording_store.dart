import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/foundation.dart';
import 'package:resource_storage/ygo_storage.dart';

import 'duel_recording.dart';

/// 对局录像本地存储：原生走应用文档目录的文件，Web 走 SharedPreferences。
/// 每份录像一个 JSON 文件，便于列表读取、删除和迁移。
final duelRecordingStoreProvider = Provider<DuelRecordingStore>(
  (ref) => DuelRecordingStore(),
);

/// 最近一局已完成的录像（内存快照）：结算页点「看回放」时优先取它，
/// 避免文件落盘尚未完成时列表还查不到。
final lastCompletedDuelRecording = ValueNotifier<DuelRecording?>(null);

class DuelRecordingStore {
  DuelRecordingStore({YgoStorage? storage})
    : _storage = storage ?? YgoStorage();

  final YgoStorage _storage;
  static const String dir = 'replays';

  Future<void> save(DuelRecording recording) async {
    if (recording.id.isEmpty) return;
    await _storage.createDir(dir);
    await _storage.writeString(
      '$dir/${recording.id}.json',
      jsonEncode(recording.toJson()),
    );
  }

  Future<List<DuelRecording>> list() async {
    final out = <DuelRecording>[];
    final files = await _storage.list(dir);
    for (final file in files) {
      if (!file.endsWith('.json')) continue;
      try {
        final text = await _storage.readString('$dir/$file');
        if (text == null || text.isEmpty) continue;
        final json = jsonDecode(text);
        if (json is Map<String, dynamic>) {
          out.add(DuelRecording.fromJson(json));
        }
      } catch (_) {
        // 损坏/旧版本文件跳过，不影响其它录像。
      }
    }
    out.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return out;
  }

  Future<DuelRecording?> load(String id) async {
    if (id.isEmpty) return null;
    try {
      final text = await _storage.readString('$dir/$id.json');
      if (text == null) return null;
      final json = jsonDecode(text);
      if (json is! Map<String, dynamic>) return null;
      return DuelRecording.fromJson(json);
    } catch (_) {
      return null;
    }
  }

  Future<void> delete(String id) async {
    if (id.isEmpty) return;
    await _storage.delete('$dir/$id.json');
  }
}
