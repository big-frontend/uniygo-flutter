import 'package:biz/duel/field/field_overlay_provider.dart';
import 'package:biz/duel/states/duel_notice.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/hud_theme.dart';

/// 场地非阻塞提醒 toast（MSG_MISSED_EFFECT / CHAIN_NEGATED / SHOW_HINT 等）。
///
/// 数据由 [FieldOverlayNotifier.showNotice] 写入，2.4s 后自动清空；
/// 没有提醒时返回空盒子，不占布局。
class DuelNoticeToast extends ConsumerWidget {
  const DuelNoticeToast({super.key, required this.scale});

  final double scale;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notice = ref.watch(fieldOverlayProvider.select((s) => s.notice));
    if (notice == null) return const SizedBox.shrink();
    final s = scale;
    final color = switch (notice.kind) {
      DuelNoticeKind.info => HudTheme.cyan,
      DuelNoticeKind.success => HudTheme.heal,
      DuelNoticeKind.warning => HudTheme.gold,
      DuelNoticeKind.danger => HudTheme.danger,
    };
    return IgnorePointer(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 180),
        child: Container(
          key: ValueKey(notice.id),
          constraints: BoxConstraints(maxWidth: 560 * s),
          padding: EdgeInsets.symmetric(horizontal: 14 * s, vertical: 8 * s),
          decoration: BoxDecoration(
            color: HudTheme.panelBg,
            borderRadius: BorderRadius.circular(12 * s),
            border: Border.all(color: color.withValues(alpha: 0.65)),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.18),
                blurRadius: 14 * s,
              ),
              const BoxShadow(color: Color(0x66000000), blurRadius: 10),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.campaign_outlined, color: color, size: 16 * s),
              SizedBox(width: 8 * s),
              Flexible(
                child: Text(
                  notice.text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: HudTheme.body.copyWith(
                    fontSize: 12 * s,
                    color: HudTheme.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
