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
    ref.read(duelRoomProvider.notifier).sendTp(goFirst);
    setState(() => _goFirst = goFirst);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(duelRoomProvider);
    final enabled = !ref.watch(
      ygoSettingsProvider.select((s) => s.autoTurnOrder),
    );
    return ColoredBox(
      color: const Color(0xFF0D1721),
      child: StageSelectionPanelHost(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                '猜拳获胜！选择先后攻',
                maxLines: 2,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Color(0xFF66FFB2),
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 14),
              TpSelect(
                enabled: enabled && _goFirst == null,
                onSendTp: _send,
              ),
              const SizedBox(height: 10),
              Text(
                _goFirst != null
                    ? _goFirst!
                        ? '已选择先攻，等待决斗开始…'
                        : '已选择后攻，等待决斗开始…'
                    : enabled
                    ? '请选择行动顺序'
                    : '自动选择先后攻中…',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFF8CA6C4),
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
