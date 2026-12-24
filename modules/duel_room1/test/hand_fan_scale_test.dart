import 'package:duel_room1/field/components/hand_fan/hand_fan_component.dart';
import 'package:duel_room1/field/components/hand_fan/hand_fan_layout.dart';
import 'package:flame/components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('layoutFor 的 handScale 同步到卡体尺寸、扇形几何与动效锚点', () {
    final bar = HandFanComponent(isSelfSide: true);
    bar.applyState(
      codes: const [1001, 1002, 1003],
      faceUp: true,
      selectedIndex: null,
      highlightedIndices: const {},
      checkedIndices: const {},
      chainOrderByIndex: const {},
      shuffleTick: 0,
    );
    final viewport = Vector2(1280, 800);
    const safe = Rect.fromLTWH(0, 0, 1280, 800);

    // 未注入缩放时保持设计基准 64×90。
    bar.layoutFor(viewportSize: viewport, safeRect: safe);
    expect(bar.scaleAmount, 1.0);
    expect(bar.cardSize, const Size(64, 90));
    expect(bar.cardOf(0)!.size.x, 64);
    expect(bar.cardOf(0)!.size.y, 90);

    // 桌面大窗：手牌等比放大，卡体与扇形槽位同源。
    bar.layoutFor(viewportSize: viewport, safeRect: safe, handScale: 1.5);
    expect(bar.scaleAmount, 1.5);
    expect(bar.cardSize, const Size(96, 135));
    expect(bar.cardOf(0)!.size.x, closeTo(96, 1e-3));
    expect(bar.cardOf(0)!.size.y, closeTo(135, 1e-3));
    expect(bar.cardCount, 3, reason: '缩放重建后手牌状态不丢失');
    final slot = bar.cardSlotRect(1);
    expect(slot.width, closeTo(96, 1e-3));
    expect(slot.height, closeTo(135, 1e-3));

    // 手机横屏：等比缩小，仍保留可区分的卡槽矩形。
    bar.layoutFor(viewportSize: viewport, safeRect: safe, handScale: .622);
    expect(bar.cardSize.width, closeTo(64 * .622, 1e-3));
    expect(bar.cardSize.height, closeTo(90 * .622, 1e-3));
    expect(bar.cardCount, 3);
    expect(bar.cardOf(2)!.size.y, closeTo(90 * .622, 1e-3));

    // 非有限/非法缩放回退到设计基准，不产生 NaN 卡位。
    bar.layoutFor(viewportSize: viewport, safeRect: safe, handScale: double.nan);
    expect(bar.scaleAmount, 1.0);
    expect(bar.cardSize, const Size(64, 90));
  });

  test('baseLineYFor 随局部缩放镜像收敛（双方关于屏幕中线对称）', () {
    for (final scale in [1.0, 1.5, .622]) {
      const height = 800.0;
      final self = HandFanComponent.baseLineYFor(
        isSelfSide: true,
        viewportHeight: height,
        edgeInset: 0,
        scale: scale,
      );
      final opp = HandFanComponent.baseLineYFor(
        isSelfSide: false,
        viewportHeight: height,
        edgeInset: 0,
        scale: scale,
      );
      expect(
        height - self,
        closeTo(opp, 1e-9),
        reason: 'scale=$scale 时双方手牌基准线仍镜像',
      );
      // 基准线到卡中心的距离随卡高缩放。
      final halfCard = HandFanLayout.cardHeight * scale / 2;
      expect(self, greaterThan(height - halfCard - 25 * scale));
      expect(self, lessThan(height));
    }
  });
}
