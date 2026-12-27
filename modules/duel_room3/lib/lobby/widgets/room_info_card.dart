import 'package:biz/duel/states/duel_room_state.dart';
import 'package:duelink/duelink.dart' hide CardInfo, ConnectionState;
import 'package:flutter/material.dart';
import 'package:resource_data/lf_table.dart';

import '../../widgets/astral_frame.dart';
import '../../theme/duel_style.dart';
import '../../theme/hud_theme.dart';

class RoomInfoCard extends StatelessWidget {
  const RoomInfoCard({
    super.key,
    required this.room,
    required this.lfTable,
    required this.onOpenBanlist,
    this.onDownload,
    this.downloadStatus,
    required this.onShowDeckCheck,
  });

  final VoidCallback onShowDeckCheck;

  final DuelRoomState room;

  final LfTable? lfTable;

  final VoidCallback? onOpenBanlist;
  final VoidCallback? onDownload;
  final String? downloadStatus;

  @override
  Widget build(BuildContext context) {
    final o = room.roomOptions;
    final mode = switch (o?.mode) {
      RoomMode.single => '单局模式',
      RoomMode.match => '三局两胜',
      RoomMode.tag => '双打 2v2',
      null => '—',
    };
    final rule = switch (o?.rule) {
      1 => 'TCG',
      2 => 'OT 混',
      _ => 'OCG',
    };
    final master = o?.duelRule.label ?? '—';
    final banlist = o == null || o.lfTableHash == 0
        ? '不限制'
        : (lfTable?.name ?? '加载中…');

    return LayoutBuilder(
      builder: (context, box) {
        final dense = box.maxHeight < 340;
        Widget row(
          String label,
          String value, {
          VoidCallback? onTap,
          bool download = false,
        }) => InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: onTap != null
                  ? 44
                  : dense
                  ? 23
                  : 36,
            ),
            child: Row(
              children: [
                Text(label, style: HudTheme.caption),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: HudTheme.body.copyWith(
                      fontSize: dense ? 12 : 14,
                      color: onTap == null ? duelTextColor : duelCyan,
                    ),
                  ),
                ),
                if (download)
                  const Tooltip(
                    message: '下载禁限表',
                    child: Icon(
                      Icons.download_rounded,
                      size: 18,
                      color: duelCyan,
                    ),
                  )
                else if (onTap != null)
                  const Icon(Icons.chevron_right, size: 16, color: duelCyan),
              ],
            ),
          ),
        );
        return Center(
          child: AstralFrame(
            color: duelGold,
            cut: 16,
            child: SingleChildScrollView(
              primary: false,
              padding: EdgeInsets.all(dense ? 10 : 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!dense)
                    Text(
                      '对局规则',
                      textAlign: TextAlign.center,
                      style: HudTheme.title.copyWith(
                        color: duelGold,
                        letterSpacing: 4,
                      ),
                    ),
                  if (!dense) const Divider(height: 24, color: duelBtnLine),
                  row('模式', '$mode · $rule'),
                  row('规则', master),
                  row(
                    '初始',
                    '手牌 ${o?.startHand ?? 5} · 抽卡 ${o?.drawCount ?? 1}',
                  ),
                  row(
                    '限时',
                    o == null || o.timeLimit == 0 ? '不限时' : '${o.timeLimit} 秒',
                  ),
                  row(
                    '禁限表',
                    downloadStatus ?? banlist,
                    onTap: onDownload ?? onOpenBanlist,
                    download: onDownload != null,
                  ),
                  row('检查卡组', o?.noCheckDeck == true ? '否' : '是'),
                  row('切洗卡组', o?.noShuffleDeck == true ? '否' : '是'),
                  if (room.selfType.isDuelist)
                    row('卡组校验', '查看校验明细', onTap: onShowDeckCheck),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
