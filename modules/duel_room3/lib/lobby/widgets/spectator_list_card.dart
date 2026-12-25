/// 05a5 观战列表浮层：人数 + 观战者列表 + 底部观战规则提示。
///
/// 只渲染实际观战者：有多少人就有多少条，不再补空位。
library;

import 'package:flutter/material.dart';

import '../../theme/duel_style.dart';
import '../../theme/hud_theme.dart';
import '../../widgets/astral_frame.dart';

class SpectatorListCard extends StatelessWidget {
  const SpectatorListCard({
    super.key,
    required this.observerCount,
    required this.selfIsObserver,
    required this.onClose,
  });

  final int observerCount;
  final bool selfIsObserver;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final count = observerCount < 0 ? 0 : observerCount;
    return SizedBox(
      width: 360,
      height: 400,
      child: AstralFrame(
        color: duelCyan,
        cut: 16,
        padding: const EdgeInsets.fromLTRB(16, 6, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('观战列表', style: HudTheme.title),
                      Text(
                        '观战 $count · 仅好友可观看',
                        style: HudTheme.caption,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: onClose,
                  tooltip: '关闭',
                  icon: const Icon(Icons.close, color: duelMuted),
                ),
              ],
            ),
            const Divider(color: duelLine),
            Expanded(
              child: count == 0
                  ? const Center(
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('暂无观战玩家', style: HudTheme.body),
                            Text('邀请好友观战后可在此查看', style: HudTheme.caption),
                          ],
                        ),
                      ),
                    )
                  : ListView.builder(
                      primary: false,
                      itemCount: count,
                      itemBuilder: (context, index) {
                        final isSelf = selfIsObserver && index == 0;
                        final color = isSelf ? duelCyan : duelTextColor;
                        return Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: duelInk,
                            border: Border.all(
                              color: isSelf ? duelCyan : duelLine,
                            ),
                          ),
                          child: Row(
                            spacing: 8,
                            children: [
                              Icon(Icons.person, size: 18, color: color),
                              Expanded(
                                child: Text(
                                  isSelf ? '你' : '观战玩家 ${index + 1}',
                                  style: HudTheme.body.copyWith(color: color),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Text('观战位 ${index + 1}', style: HudTheme.caption),
                            ],
                          ),
                        );
                      },
                    ),
            ),
            const Text('观战者仅可查看双方手牌以外的场面', style: HudTheme.caption),
          ],
        ),
      ),
    );
  }
}
