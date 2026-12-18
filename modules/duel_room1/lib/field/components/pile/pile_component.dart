import 'package:flame/components.dart';
import 'package:flame/text.dart';
import 'package:flutter/material.dart';

import '../../util/duel_field_layout.dart';
import '../slot/slot_component.dart';
import 'deck_shuffle_effect.dart';

/// r1 单侧牌堆组件（主卡组 / 额外卡组 / 墓地 / 除外各实例化一个）。
///
/// 继承 [SlotComponent] 复用格子边框、hover、高亮与点击路由；
/// 牌堆自身负责：
/// - 顶牌预览（由外层写入挂载的 [CardComponent]）；
/// - 自身张数角标绘制；
/// - 主卡组 / 额外卡组的洗切动画 [playShuffle]。
///
/// 跨区域移动飞牌、召唤等联动表现仍属于场地 / VFX 回放层，不在此处。
class PileComponent extends SlotComponent {
  PileComponent({
    required super.label,
    super.isEMZ,
    super.highlight,
    required this.pileKey,
  });

  /// 逻辑牌堆 key：self_deck / opp_deck / self_extra / opp_extra /
  /// self_grave / opp_grave / self_removed / opp_removed。
  final String pileKey;

  int? _count;

  /// 当前牌堆张数（null = 不显示角标）。
  int? get count => _count;

  final _PileCountOverlay _countOverlay = _PileCountOverlay();

  /// 更新牌堆张数角标（由 [ZoneGridComponent] 同步状态时写入）。
  void setCount(int? count) {
    _count = count;
    _countOverlay.count = count;
  }

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    add(_countOverlay);
  }

  /// 播放牌堆自身的洗切动效（由 VFX 回放层按快照 tick 触发）。
  ///
  /// 动效以子组件挂在牌堆槽位中心，随牌堆位置一起移动；播完自行移除。
  void playShuffle() {
    final count = _count ?? 0;
    if (count <= 0) return;
    add(
      DeckShuffleEffect(
        position: Vector2(size.x / 2, size.y / 2),
        count: count,
      ),
    );
  }
}

/// 牌堆张数角标：层叠在顶卡 / 高亮层之上，避免被卡面遮住。
class _PileCountOverlay extends PositionComponent {
  _PileCountOverlay() : super(priority: 2);

  int? count;

  static final _badgePaint = Paint()..color = const Color(0xD90A101A);
  static final _textPaint = TextPaint(
    style: const TextStyle(
      color: Colors.white,
      fontSize: 9,
      fontWeight: FontWeight.w800,
      fontFamily: 'Orbitron',
      height: 1,
    ),
  );

  @override
  void render(Canvas canvas) {
    final value = count;
    if (value == null) return;
    canvas.save();
    canvas.translate(
      DuelFieldLayout.slotHitWidth / 2,
      DuelFieldLayout.slotHitHeight / 2,
    );
    final text = '$value';
    final metrics = _textPaint.getLineMetrics(text);
    const padX = 5.0;
    const badgeH = 14.0;
    final badgeW = metrics.width + padX * 2;
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        DuelFieldLayout.slotWidth / 2 - 3 - badgeW,
        DuelFieldLayout.slotHeight / 2 - 3 - badgeH,
        badgeW,
        badgeH,
      ),
      const Radius.circular(7),
    );
    canvas.drawRRect(rect, _badgePaint);
    _textPaint.render(
      canvas,
      text,
      Vector2(rect.center.dx, rect.center.dy),
      anchor: Anchor.center,
    );
    canvas.restore();
  }
}
