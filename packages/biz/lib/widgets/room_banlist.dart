import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:resource_data/lf_table.dart';

import '../duel/room/duel_room_provider.dart';

/// 房间按指定 hash 读表。服务尚未预加载时，即使默认表也提供重试入口。
class RoomBanlist extends ConsumerStatefulWidget {
  RoomBanlist({required this.hash, required this.builder})
    : super(key: ValueKey(hash));

  final int hash;
  final Widget Function(LfTable? table, String? status, VoidCallback? retry)
  builder;

  @override
  ConsumerState<RoomBanlist> createState() => _RoomBanlistState();
}

class _RoomBanlistState extends ConsumerState<RoomBanlist> {
  bool _busy = false;
  String? _failure;

  Future<void> _retry() async {
    if (_busy) return;
    setState(() => _busy = true);
    String? failure;
    try {
      final found = await ref
          .read(duelRoomProvider.notifier)
          .downloadRoomBanlist(widget.hash);
      if (!found) failure = '未找到房间禁限表';
    } catch (_) {
      failure = '下载失败';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failure = failure;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_busy) return widget.builder(null, '下载中…', null);
    LfTable? table;
    try {
      table = ref.read(duelRoomProvider.notifier).getLfTable(widget.hash);
    } catch (_) {
      return widget.builder(null, _failure ?? '未加载', _retry);
    }
    if (table == null && widget.hash != 0) {
      return widget.builder(null, _failure ?? '未加载', _retry);
    }
    return widget.builder(table, null, null);
  }
}
