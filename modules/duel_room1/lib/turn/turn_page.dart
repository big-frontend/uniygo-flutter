import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/settings/ygo_settings_provider.dart';
import 'package:duel_room1/turn/widgets/select_turn.dart';
import 'package:duel_room1/widgets/stage_selection_panel_host.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// ③ 选择先后攻页。
class TurnPage extends ConsumerStatefulWidget {
  const TurnPage({super.key});

  @override
  ConsumerState<TurnPage> createState() => _TurnPageState();
}

class _TurnPageState extends ConsumerState<TurnPage> {
  bool? _goFirst;

  void _send(bool goFirst) {
    if (_goFirst != null) return;
    ref.read(duelRoomProvider.notifier).sendTp(goFirst);
    setState(() => _goFirst = goFirst);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = !ref.watch(
      ygoSettingsProvider.select((s) => s.autoTurnOrder),
    );
    return StageSelectionPanelHost(
      title: '选择先后攻',
      caption: 'TURN ORDER',
      seconds: enabled && _goFirst == null ? 10 : null,
      status: _goFirst == null
          ? '自动选择先后攻中…'
          : '已选择${_goFirst! ? "先攻" : "后攻"}，等待决斗开始…',
      child: TpSelect(
        enabled: enabled && _goFirst == null,
        selected: _goFirst,
        onSendTp: _send,
      ),
    );
  }
}
