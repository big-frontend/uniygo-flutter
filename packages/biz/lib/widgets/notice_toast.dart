import 'package:biz/duel/states/duel_notice.dart';
import 'package:flutter/material.dart';

/// 赛博 HUD 语义色（与 modules/duel_room3 的 HudTheme 保持一致）。
const _panelBg = Color(0xE60B0A1C);
const _cyan = Color(0xFF22E6FF);
const _heal = Color(0xFFB4FF39);
const _gold = Color(0xFFFF2D95);
const _danger = Color(0xFFFF3B5C);
const _textPrimary = Color(0xFFEAF6FF);

/// 场地非阻塞提醒 toast（MSG_MISSED_EFFECT / CHAIN_NEGATED / SHOW_HINT 等）。
///
/// 数据由战报层写入（并负责定时清空）；
/// 没有提醒时返回空盒子，不占布局。
class NoticeToast extends StatelessWidget {
  const NoticeToast({super.key, required this.scale, required this.notice});

  /// HUD 等比缩放系数。
  final double scale;

  /// 当前提醒（null = 无提醒，渲染空盒子）；由调用方从
  /// inspectorProvider 取值后传入。
  final DuelNotice? notice;

  @override
  Widget build(BuildContext context) {
    final notice = this.notice;
    if (notice == null) return const SizedBox.shrink();
    final s = scale;
    final color = switch (notice.kind) {
      DuelNoticeKind.info => _cyan,
      DuelNoticeKind.success => _heal,
      DuelNoticeKind.warning => _gold,
      DuelNoticeKind.danger => _danger,
    };
    return IgnorePointer(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 180),
        child: Container(
          key: ValueKey(notice.id),
          constraints: BoxConstraints(maxWidth: 560 * s),
          padding: EdgeInsets.symmetric(horizontal: 14 * s, vertical: 8 * s),
          decoration: BoxDecoration(
            color: _panelBg,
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
                  style: TextStyle(
                    color: _textPrimary,
                    fontSize: 12 * s,
                    letterSpacing: 0.3,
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
