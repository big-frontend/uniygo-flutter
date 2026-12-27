import '../../duel_room_layout.dart';
import '../../theme/duel_theme.dart';
import '../../widgets/arena.dart';
import 'package:biz/widgets/banlist_detail_dialog.dart';
import 'package:flutter/material.dart';
import 'package:duelink/duelink.dart' hide CardInfo;
import 'package:resource_data/ygo_data.dart' show CardInfo, LfTable;

/// 房间「卡片允许规则」取值（RoomOptions.rule 的协议值；
/// duelink 暂无对应枚举，先就地命名，避免裸整数 switch）。
const _ruleOcg = 0; // OCG
const _ruleTcg = 1; // TCG
const _ruleOcgTcgMixed = 2; // OT 混
const _ruleCustomCards = 3; // 自制卡
const _ruleNoExclusive = 4; // 专有卡禁止
const _ruleAllCards = 5; // 所有卡片

class RoomInfoPanel extends StatelessWidget {
  final RoomOptions opts;
  final LfTable? lfTable;

  /// 禁限表是否仍在加载中（与 [lfTableFailed] 互斥）。
  final bool lfTableLoading;

  /// 禁限表加载是否失败（如禁限表服务未就绪）。
  final bool lfTableFailed;
  final String? downloadStatus;
  final VoidCallback? onDownload;
  final Future<CardInfo?> Function(int code) cardLoader;

  const RoomInfoPanel({
    super.key,
    required this.opts,
    this.lfTable,
    this.downloadStatus,
    this.onDownload,
    this.lfTableLoading = false,
    this.lfTableFailed = false,
    required this.cardLoader,
  });

  @override
  Widget build(BuildContext context) {
    final spec = DuelRoomLayout.of(context);
    final s = spec.stageBodyScale;
    final modeStr = switch (opts.mode) {
      RoomMode.single => '单局模式',
      RoomMode.match => '三局两胜',
      RoomMode.tag => '双打模式',
    };
    final ruleStr = switch (opts.rule) {
      _ruleOcg => 'OCG',
      _ruleTcg => 'TCG',
      _ruleOcgTcgMixed => 'OT 混',
      _ruleCustomCards => '自制卡',
      _ruleNoExclusive => '专有卡禁止',
      _ruleAllCards => '所有卡片',
      _ => '未知',
    };
    final duelRuleStr = opts.duelRule.label;

    return ArenaPanel(
      padding: EdgeInsets.all(spec.stagePanelPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ArenaSection(Icons.tune_rounded, '房间规则'),
          SizedBox(height: 16 * s),
          Text(
            '$modeStr · $ruleStr',
            style: TextStyle(
              color: DuelTheme.ivory,
              fontSize: 18 * s,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 5 * s),
          Text(
            duelRuleStr,
            style: TextStyle(color: DuelTheme.textSecondary, fontSize: 14 * s),
          ),
          SizedBox(height: 18 * s),
          Row(
            children: [
              _stat('初始 LP', '${opts.startLp}', s),
              _stat('起手', '${opts.startHand}', s),
              _stat('抽卡', '${opts.drawCount}', s),
            ],
          ),
          Divider(height: 34 * s, color: DuelTheme.panelBorder),
          _rule('回合时限', opts.timeLimit > 0 ? '${opts.timeLimit} 秒' : '无限制', s),
          if (opts.autoDeath) _rule('自动超时', '40 分钟', s),
          _rule('检查卡组', opts.noCheckDeck ? '关闭' : '开启', s),
          _rule('切洗卡组', opts.noShuffleDeck ? '关闭' : '开启', s),
          SizedBox(height: 8 * s),
          Material(
            color: DuelTheme.background.withAlpha(125),
            borderRadius: BorderRadius.circular(6),
            child: InkWell(
              onTap: lfTable == null
                  ? onDownload
                  : () => BanlistDetailDialog.show(
                      context,
                      lfTable: lfTable!,
                      cardLoader: cardLoader,
                    ),
              child: Padding(
                padding: EdgeInsets.all(12 * s),
                child: Row(
                  children: [
                    Icon(
                      Icons.gavel_rounded,
                      color: DuelTheme.gold,
                      size: 17 * s,
                    ),
                    SizedBox(width: 8 * s),
                    Expanded(
                      child: Text(
                        '禁限卡表 · ${_banlistText()}',
                        style: TextStyle(
                          color: lfTable == null
                              ? DuelTheme.textBody
                              : DuelTheme.accent,
                          fontSize: 13 * s,
                        ),
                      ),
                    ),
                    if (onDownload != null)
                      Tooltip(
                        message: '下载禁限表',
                        child: Icon(
                          Icons.download_rounded,
                          color: DuelTheme.accent,
                          size: 20 * s,
                        ),
                      ),
                    if (lfTable != null)
                      Icon(
                        Icons.chevron_right,
                        color: DuelTheme.accent,
                        size: 18 * s,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _stat(String name, String value, double s) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          name,
          style: TextStyle(color: DuelTheme.textSecondary, fontSize: 12 * s),
        ),
        SizedBox(height: 4 * s),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: DuelTheme.display.copyWith(
              color: DuelTheme.gold,
              fontSize: 23 * s,
              letterSpacing: 1,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _rule(String name, String value, double s) => Padding(
    padding: EdgeInsets.symmetric(vertical: 6 * s),
    child: Row(
      children: [
        Expanded(
          child: Text(
            name,
            style: TextStyle(color: DuelTheme.textSecondary, fontSize: 14 * s),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: DuelTheme.textBody,
            fontSize: 14 * s,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );

  /// 禁限表行文案：加载中/失败不再伪装成「不限制」。
  String _banlistText() {
    if (lfTable != null) return lfTable!.name;
    if (downloadStatus != null) return downloadStatus!;
    if (lfTableFailed) return '未知（加载失败）';
    if (lfTableLoading) return '加载中…';
    return '不限制';
  }
}
