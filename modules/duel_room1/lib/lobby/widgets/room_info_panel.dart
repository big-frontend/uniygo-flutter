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
  final Future<CardInfo?> Function(int code) cardLoader;

  const RoomInfoPanel({
    super.key,
    required this.opts,
    this.lfTable,
    this.lfTableLoading = false,
    this.lfTableFailed = false,
    required this.cardLoader,
  });

  @override
  Widget build(BuildContext context) {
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
    final duelRuleStr = switch (opts.duelRule) {
      DuelRule.mr3 => '大师规则 3',
      DuelRule.mr4 => '新大师规则',
      DuelRule.mr2020 => '大师规则 2020',
    };

    return ArenaPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ArenaSection(Icons.tune_rounded, '房间规则'),
          const SizedBox(height: 16),
          Text(
            '$modeStr · $ruleStr',
            style: const TextStyle(
              color: DuelTheme.ivory,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            duelRuleStr,
            style: const TextStyle(
              color: DuelTheme.textSecondary,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              _stat('初始 LP', '${opts.startLp}'),
              _stat('起手', '${opts.startHand}'),
              _stat('抽卡', '${opts.drawCount}'),
            ],
          ),
          const Divider(height: 34, color: DuelTheme.panelBorder),
          _rule('回合时限', opts.timeLimit > 0 ? '${opts.timeLimit} 秒' : '无限制'),
          if (opts.autoDeath) _rule('自动超时', '40 分钟'),
          _rule('检查卡组', opts.noCheckDeck ? '关闭' : '开启'),
          _rule('切洗卡组', opts.noShuffleDeck ? '关闭' : '开启'),
          const SizedBox(height: 8),
          Material(
            color: DuelTheme.background.withAlpha(125),
            borderRadius: BorderRadius.circular(6),
            child: InkWell(
              onTap: lfTable == null
                  ? null
                  : () => BanlistDetailDialog.show(
                      context,
                      lfTable: lfTable!,
                      cardLoader: cardLoader,
                    ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    const Icon(
                      Icons.gavel_rounded,
                      color: DuelTheme.gold,
                      size: 17,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '禁限卡表 · ${_banlistText()}',
                        style: TextStyle(
                          color: lfTable == null
                              ? DuelTheme.textBody
                              : DuelTheme.accent,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    if (lfTable != null)
                      const Icon(
                        Icons.chevron_right,
                        color: DuelTheme.accent,
                        size: 18,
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

  Widget _stat(String name, String value) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          name,
          style: const TextStyle(color: DuelTheme.textSecondary, fontSize: 12),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: DuelTheme.display.copyWith(
              color: DuelTheme.gold,
              fontSize: 23,
              letterSpacing: 1,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _rule(String name, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Expanded(
          child: Text(
            name,
            style: const TextStyle(
              color: DuelTheme.textSecondary,
              fontSize: 14,
            ),
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            color: DuelTheme.textBody,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );

  /// 禁限表行文案：加载中/失败不再伪装成「不限制」。
  String _banlistText() {
    if (lfTable != null) return lfTable!.name;
    if (lfTableFailed) return '未知（加载失败）';
    if (lfTableLoading) return '加载中…';
    return '不限制';
  }
}
