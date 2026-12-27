import 'package:biz/duel/states/duel_board_state.dart';
import 'package:duel_room1/theme/duel_theme.dart';
import 'package:duelink/duelink.dart' show CardDestroyKind;
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// 卡片破坏表现的参数：按 [CardDestroyKind] 区分颜色与强度。
@immutable
class CardDestroyFeedback {
  const CardDestroyFeedback({
    required this.kind,
    required this.color,
    required this.flashDuration,
    required this.flashAlpha,
    required this.burst,
    required this.slotFlashDuration,
  });

  final CardDestroyKind kind;

  /// 全屏闪光与源槽位脉冲颜色。
  final Color color;

  /// 全屏闪光时长（秒）。
  final double flashDuration;

  /// 全屏闪光最大不透明度（强度）。
  final double flashAlpha;

  /// 是否带中心扩散环。
  final bool burst;

  /// 源槽位脉冲时长（秒）。
  final double slotFlashDuration;
}

/// 由移动事件推导破坏反馈；非破坏移动（普通送墓/回手/额外卡组/解放等）
/// 返回 null，回放层据此不触发任何破坏表现。
CardDestroyFeedback? cardDestroyFeedbackFor(CardMoveEvent event) {
  final kind = event.destroyKind;
  if (kind == null) return null;
  return cardDestroyFeedbackOf(kind);
}

/// 破坏类型 → 反馈参数：战斗破坏最重（暖红 + 更强闪光/更久脉冲），
/// 效果破坏次之（紫色），代价/其它更轻。
CardDestroyFeedback cardDestroyFeedbackOf(CardDestroyKind kind) {
  return switch (kind) {
    CardDestroyKind.battle => const CardDestroyFeedback(
      kind: CardDestroyKind.battle,
      color: Color(0xFFFF6B4A),
      flashDuration: 0.42,
      flashAlpha: 0.30,
      burst: true,
      slotFlashDuration: 0.6,
    ),
    CardDestroyKind.effect => const CardDestroyFeedback(
      kind: CardDestroyKind.effect,
      color: Color(0xFFB388FF),
      flashDuration: 0.36,
      flashAlpha: 0.22,
      burst: true,
      slotFlashDuration: 0.55,
    ),
    CardDestroyKind.cost => const CardDestroyFeedback(
      kind: CardDestroyKind.cost,
      color: DuelTheme.warning,
      flashDuration: 0.28,
      flashAlpha: 0.14,
      burst: false,
      slotFlashDuration: 0.4,
    ),
    CardDestroyKind.other => const CardDestroyFeedback(
      kind: CardDestroyKind.other,
      color: DuelTheme.danger,
      flashDuration: 0.34,
      flashAlpha: 0.20,
      burst: true,
      slotFlashDuration: 0.5,
    ),
  };
}
