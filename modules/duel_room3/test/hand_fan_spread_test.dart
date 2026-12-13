import 'dart:math' as math;
import 'package:duel_room3/field/components/hand_fan/hand_fan_geometry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('展开排布（spread）', () {
    test('相邻卡心间距不小于卡宽：不再遮住效果文字', () {
      for (final n in [2, 3, 5, 6, 8, 10, 12]) {
        final p = HandFanProfile.selfSpread(n);
        expect(
          p.gapFor(n),
          greaterThanOrEqualTo(p.cardW),
          reason: 'n=$n',
        );
        expect(p.gapFor(n), lessThanOrEqualTo(p.cardW + 6 + 1e-9));
      }
    });

    test('仍是扇形：卡心递增、倾角递增、中间最高', () {
      const n = 6;
      final p = HandFanProfile.selfSpread(n);
      final poses = [for (var i = 0; i < n; i++) p.poseAt(i, n)];
      for (var i = 1; i < n; i++) {
        expect(poses[i].centerX, greaterThan(poses[i - 1].centerX));
        // 越往右倾角越小（右端顺时针 = 负角），所以是递减。
        expect(poses[i].angle, lessThan(poses[i - 1].angle));
      }
      // 左端逆时针（正角）、右端顺时针（负角）：向两侧摊开。
      expect(poses.first.angle, greaterThan(0));
      expect(poses.last.angle, lessThan(0));
      // 凸弧：中间那张顶边最高，两端依次下沉。
      expect(poses[2].top, lessThan(poses[1].top));
      expect(poses[1].top, lessThan(poses[0].top));
      // 整排落在盒宽内。
      expect(poses[n - 1].centerX - poses[0].centerX, lessThan(p.boxW));
    });

    test('放射扇形：卡心落在同一圆弧上，绕扇心旋转', () {
      const n = 6;
      final p = HandFanProfile.selfSpread(n);
      final poses = [for (var i = 0; i < n; i++) p.poseAt(i, n)];
      // 半径 = 间距 / 步进(rad)，外侧下沉超过上限时按上限收紧。
      final stepRad = p.stepAngleDeg * math.pi / 180;
      final thetaMax = (n - 1) / 2 * stepRad;
      final radius = math.min(
        p.gapFor(n) / stepRad,
        HandFanProfile.maxRadialDrop / (1 - math.cos(thetaMax)),
      );
      // 扇心（世界设计坐标）：x = 盒心，y = arcTop + 半卡高 + R。
      final pivotX = p.boxW / 2;
      final pivotY = p.arcTop + p.cardH / 2 + radius;
      for (final pose in poses) {
        final cx = pose.centerX;
        final cy = pose.top + pose.height / 2;
        final d = math.sqrt(
          math.pow(cx - pivotX, 2) + math.pow(cy - pivotY, 2),
        );
        expect(d, closeTo(radius, 1e-6));
      }
      // 倾角与偏移一一对应（卡面始终指向扇心）。
      for (var i = 0; i < n; i++) {
        final off = i - (n - 1) / 2;
        expect(
          poses[i].angle,
          closeTo(-off * p.stepAngleDeg * math.pi / 180, 1e-9),
        );
      }
    });

    test('设计稿规格不受影响（54.4 叠法保留）', () {
      expect(HandFanProfile.selfBase.centerGap, 54.4);
      expect(HandFanProfile.selfBase.cardW, 89);
    });
  });
}