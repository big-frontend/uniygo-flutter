import 'package:flutter/material.dart';
import '../../widgets/arena.dart';
import '../../theme/duel_theme.dart';
import 'package:flutter/widget_previews.dart';
import 'package:resource_data/card_info.dart' show CardInfo;

import 'package:biz/duel/states/duel_room_state.dart' show SidingZone;

/// 换备面板（match 模式局间换 Side Deck）。
///
/// 展示 + 回调：换备构成、基准数量与全部操作由
/// [DuelRoomNotifier] 驱动；本组件仅持有「确认提交中」的本地防抖标记。
///
/// 交互约定（YGOPro 换备规则）：
/// - 主卡组卡片点击后移入副卡组；额外卡组卡片点击后移入副卡组；
/// - 副卡组按卡片类型回到主卡组或额外卡组。
/// - 主卡组 ↔ 额外卡组之间不允许直接交换；
/// - 各分区数量与基准一致时「确认换备」才可点击。
class SideDeckingPanel extends StatefulWidget {
  /// 自己是否为决斗者；观战者只显示等待状态。
  final bool isDuelist;

  /// 正在编辑的换备构成；null 表示数据尚未初始化完成。
  final List<CardInfo>? sidingMain;
  final List<CardInfo>? sidingExtra;
  final List<CardInfo>? sidingSide;

  /// 换备数据初始化是否失败（持久标志，区别于加载中）。
  final bool sidingInitFailed;

  /// 初始化失败后的重试回调（null 表示当前不可重试）。
  final VoidCallback? onRetryInit;

  /// 基准数量（换备前后各分区数量必须保持一致）。
  final int baselineMainCount;
  final int baselineExtraCount;
  final int baselineSideCount;

  /// 移动卡片回调：[SidingZone.from] → [SidingZone.to]，下标为 from 分区内位置。
  final void Function(SidingZone from, SidingZone to, int index) onMoveCard;

  /// 恢复为基准构成。
  final VoidCallback onReset;

  /// 确认换备（提交卡组并 ready）；返回的 Future 在提交完成后结束，
  /// 面板据此在提交期间禁用按钮，防止禁限校验往返时双击重复提交。
  final Future<void> Function() onConfirm;

  const SideDeckingPanel({
    super.key,
    required this.isDuelist,
    required this.sidingMain,
    required this.sidingExtra,
    required this.sidingSide,
    this.sidingInitFailed = false,
    this.onRetryInit,
    required this.baselineMainCount,
    required this.baselineExtraCount,
    required this.baselineSideCount,
    required this.onMoveCard,
    required this.onReset,
    required this.onConfirm,
  });

  @override
  State<SideDeckingPanel> createState() => _SideDeckingPanelState();
}

class _SideDeckingPanelState extends State<SideDeckingPanel> {
  /// 确认提交中（含禁限校验的网络往返）：期间禁用按钮防重复提交。
  bool _submitting = false;

  bool get _countsValid =>
      widget.sidingMain != null &&
      widget.sidingExtra != null &&
      widget.sidingSide != null &&
      widget.sidingMain!.length == widget.baselineMainCount &&
      widget.sidingExtra!.length == widget.baselineExtraCount &&
      widget.sidingSide!.length == widget.baselineSideCount;

  Future<void> _confirm() async {
    if (_submitting) return;
    setState(() => _submitting = true);
    try {
      await widget.onConfirm();
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final available =
        widget.isDuelist &&
        widget.sidingMain != null &&
        widget.sidingExtra != null &&
        widget.sidingSide != null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!available) ...[
          const ArenaHeading('局间换备', 'SIDE DECK'),
          const SizedBox(height: 22),
          Text(
            !widget.isDuelist
                ? '决斗者换备中…'
                : widget.sidingInitFailed
                ? '换备数据初始化失败'
                : '正在准备换备数据…',
            style: const TextStyle(color: DuelTheme.textBody, fontSize: 16),
          ),
          if (widget.isDuelist && widget.sidingInitFailed)
            TextButton(onPressed: widget.onRetryInit, child: const Text('重试')),
        ] else ...[
          Flexible(
            child: LayoutBuilder(
              builder: (context, box) {
                final wide = box.maxWidth >= 800 && box.maxHeight >= 320;
                final main = Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _zone(
                      SidingZone.main,
                      '主卡组',
                      widget.sidingMain!,
                      widget.baselineMainCount,
                    ),
                    const SizedBox(height: 14),
                    _zone(
                      SidingZone.extra,
                      '额外卡组',
                      widget.sidingExtra!,
                      widget.baselineExtraCount,
                    ),
                  ],
                );
                final side = _zone(
                  SidingZone.side,
                  '副卡组',
                  widget.sidingSide!,
                  widget.baselineSideCount,
                );
                const header = Padding(
                  padding: EdgeInsets.only(bottom: 18),
                  child: ArenaHeading('局间换备', 'SIDE DECK', size: 28),
                );
                if (!wide) {
                  return SingleChildScrollView(
                    child: Column(
                      children: [
                        header,
                        main,
                        const SizedBox(height: 14),
                        side,
                      ],
                    ),
                  );
                }
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    header,
                    Flexible(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 2,
                            child: SingleChildScrollView(
                              primary: false,
                              child: main,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: SingleChildScrollView(
                              primary: false,
                              child: side,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  _countsValid ? '各区数量已匹配' : '请恢复各区原有张数',
                  style: TextStyle(
                    color: _countsValid ? DuelTheme.ready : DuelTheme.warning,
                    fontSize: 14,
                  ),
                ),
              ),
              IconButton(
                onPressed: _submitting ? null : widget.onReset,
                tooltip: '重置',
                icon: const Icon(Icons.restart_alt, color: DuelTheme.textBody),
              ),
              const SizedBox(width: 8),
              ArenaAction(
                key: const ValueKey('side-decking-confirm'),
                label: _submitting ? '提交中…' : '确认换备',
                icon: Icons.check_rounded,
                onPressed: _countsValid && !_submitting ? _confirm : null,
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _zone(
    SidingZone zone,
    String title,
    List<CardInfo> cards,
    int target,
  ) {
    final side = zone == SidingZone.side;
    return ArenaPanel(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ArenaSection(
            switch (zone) {
              SidingZone.main => Icons.style_outlined,
              SidingZone.extra => Icons.auto_awesome_outlined,
              SidingZone.side => Icons.inventory_2_outlined,
            },
            title,
            trailing: Text(
              '${cards.length} / $target',
              style: TextStyle(
                fontSize: 15,
                color: cards.length == target
                    ? DuelTheme.ready
                    : DuelTheme.warning,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 7),
          Text(
            side ? '点击卡名移回对应卡组' : '点击卡名移入副卡组',
            style: const TextStyle(
              fontSize: 13,
              color: DuelTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          if (cards.isEmpty)
            const Text('（空）', style: TextStyle(color: DuelTheme.textMuted))
          else
            LayoutBuilder(
              builder: (context, box) {
                final columns = side
                    ? 1
                    : (box.maxWidth / 158).floor().clamp(1, 5);
                final width = (box.maxWidth - (columns - 1) * 6) / columns;
                return Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (int i = 0; i < cards.length; i++)
                      SizedBox(width: width, child: _card(cards[i], zone, i)),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _card(CardInfo card, SidingZone from, int index) {
    final name = card.name.isEmpty ? '${card.code}' : card.name;
    final extra = card.isFusion || card.isSynchro || card.isXyz || card.isLink;
    final to = from != SidingZone.side
        ? SidingZone.side
        : extra
        ? SidingZone.extra
        : SidingZone.main;
    final target = switch (to) {
      SidingZone.side => '副卡组',
      SidingZone.main => '主卡组',
      SidingZone.extra => '额外卡组',
    };
    final tone = extra ? DuelTheme.gold : DuelTheme.accent;
    return Tooltip(
      message: '$name → $target',
      child: Semantics(
        label: '将 $name 移入$target',
        button: true,
        enabled: !_submitting,
        child: Material(
          color: DuelTheme.panelHigh,
          borderRadius: BorderRadius.circular(6),
          child: InkWell(
            onTap: _submitting
                ? null
                : () => widget.onMoveCard(from, to, index),
            child: Container(
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(
                children: [
                  Container(width: 3, height: 18, color: tone),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      name,
                      style: const TextStyle(
                        color: DuelTheme.textBody,
                        fontSize: 13,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (from == SidingZone.side)
                    Text(
                      extra ? '→ 额外' : '→ 主',
                      style: TextStyle(color: tone, fontSize: 12),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

@Preview(
  name: 'SideDeckingPanel',
  size: Size(340, 320),
  brightness: Brightness.dark,
)
Widget previewSideDeckingPanel() => SideDeckingPanel(
  isDuelist: true,
  sidingMain: const [
    CardInfo(code: 89631139, type: 0x11, name: '青眼白龙'),
    CardInfo(code: 89631140, type: 0x11, name: '青眼白龙'),
    CardInfo(code: 46986414, type: 0x21, name: '黑魔术师'),
  ],
  sidingExtra: const [CardInfo(code: 12345678, type: 0x41, name: '青眼究极龙')],
  sidingSide: const [
    CardInfo(code: 11111111, type: 0x2, name: '旋风'),
    CardInfo(code: 22222222, type: 0x4, name: '圣防护罩'),
  ],
  baselineMainCount: 3,
  baselineExtraCount: 2,
  baselineSideCount: 1,
  onMoveCard: (_, _, _) {},
  onReset: () {},
  onConfirm: () async {},
);
