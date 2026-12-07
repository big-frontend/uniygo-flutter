import 'package:duel_room3/field/components/hand_fan/hand_fan_component.dart';
import 'package:duel_room3/field/components/hand_fan/hand_fan_geometry.dart';
import 'package:duel_room3/field/components/hand_fan/hand_fan_layout.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart';

/// 手牌扇形几何 + 重排动画单测：
/// 等尺寸卡绕卡心旋转成拱形扇面，卡心随偏离中心递减上浮（凸弧）；
/// 我方从左到右、对方（[mirrored]）从右到左，互为镜像。
void main() {
  const maxWidth = 620.0;

  HandFanLayout layout(
    int count, {
    double width = maxWidth,
    bool mirrored = false,
  }) => HandFanLayout(count: count, maxWidth: width, mirrored: mirrored);

  group('HandFanLayout 横排几何', () {
    test('单张牌居中，水平偏移为 0', () {
      final fan = layout(1);
      expect(fan.centerDx(0), closeTo(0, 1e-9));
      expect(fan.leftOf(0), closeTo((maxWidth - 64) / 2, 1e-9));
    });

    test('左右镜像：我方从左到右、对方从右到左', () {
      for (final count in [2, 5, 8]) {
        final normal = layout(count);
        final mirror = layout(count, mirrored: true);
        for (var i = 0; i < count; i++) {
          expect(mirror.centerDx(i), closeTo(-normal.centerDx(i), 1e-9));
        }
        // 下标 0：我方在左、对方在右。
        expect(normal.centerDx(0), lessThan(0));
        expect(mirror.centerDx(0), greaterThan(0));
      }
    });

    test('对称性：奇数张左右镜像', () {
      final fan = layout(5);
      expect(fan.centerDx(0), closeTo(-fan.centerDx(4), 1e-9));
      expect(fan.centerDx(1), closeTo(-fan.centerDx(3), 1e-9));
      expect(fan.centerDx(2), closeTo(0, 1e-9));
    });

    test('对称性：偶数张中心落在偏左半张，仍左右镜像', () {
      final fan = layout(4);
      expect(fan.centerIndex, closeTo(1.5, 1e-9));
      expect(fan.centerDx(0), closeTo(-fan.centerDx(3), 1e-9));
      expect(fan.centerDx(1), closeTo(-fan.centerDx(2), 1e-9));
    });

    test('压缩：卡数增大时间距单调不增，且落在 [minSpacing, baseSpacing]', () {
      var previous = double.infinity;
      for (var count = 1; count <= 40; count++) {
        final fan = layout(count);
        expect(
          fan.spacing,
          lessThanOrEqualTo(previous + 1e-9),
          reason: 'count=$count 的间距不应变大',
        );
        expect(
          fan.spacing,
          greaterThanOrEqualTo(HandFanLayout.minSpacing),
          reason: 'count=$count 不应低于 minSpacing',
        );
        expect(fan.spacing, lessThanOrEqualTo(HandFanLayout.baseSpacing));
        previous = fan.spacing;
      }
      expect(layout(3).spacing, closeTo(HandFanLayout.baseSpacing, 1e-9));
      expect(layout(40).spacing, closeTo(HandFanLayout.minSpacing, 1e-9));
      expect(layout(40).spacing, lessThan(layout(10).spacing));
    });

    test('压缩后整排宽度不超出可用宽度', () {
      for (final count in <int>[2, 9, 12, 20]) {
        expect(layout(count).totalWidth, lessThanOrEqualTo(maxWidth));
      }
    });

    test('凸弧：中心卡升起最高，两侧递减至 0', () {
      final fan = layout(5);
      expect(fan.arcLiftAt(2), closeTo(HandFanLayout.arcLift, 1e-9));
      expect(fan.arcLiftAt(1), greaterThan(0));
      expect(fan.arcLiftAt(0), closeTo(0, 1e-9));
      // 左右对称
      expect(fan.arcLiftAt(1), closeTo(fan.arcLiftAt(3), 1e-9));
      expect(fan.arcLiftAt(0), closeTo(fan.arcLiftAt(4), 1e-9));
    });

    test('放射旋转：中心 0，左右反号且随距离增大', () {
      final fan = layout(5);
      expect(fan.angleAt(2), closeTo(0, 1e-9));
      expect(fan.angleAt(0), lessThan(0));
      expect(fan.angleAt(4), greaterThan(0));
      expect(fan.angleAt(0), closeTo(-fan.angleAt(4), 1e-9));
      expect(fan.angleAt(0).abs(), greaterThan(fan.angleAt(1).abs()));
      // 镜像后角度也反过来（对方扇面左右互换）。
      final mirror = layout(5, mirrored: true);
      expect(mirror.angleAt(0), closeTo(-fan.angleAt(0), 1e-9));
    });

    test('leftOf 保持卡心与可用宽度中心对齐', () {
      for (final count in <int>[1, 2, 5, 13, 30]) {
        for (final mirrored in [false, true]) {
          final fan = layout(count, mirrored: mirrored);
          for (var i = 0; i < count; i++) {
            expect(
              fan.leftOf(i) + HandFanLayout.cardWidth / 2,
              closeTo(maxWidth / 2 + fan.centerDx(i), 1e-9),
              reason: 'count=$count i=$i mirrored=$mirrored',
            );
          }
        }
      }
    });

    test('首末卡不越出可用宽度（自然间距时）', () {
      for (final count in <int>[1, 2, 3, 8]) {
        final fan = layout(count);
        expect(fan.leftOf(0), greaterThanOrEqualTo(0));
        expect(
          fan.leftOf(count - 1) + HandFanLayout.cardWidth,
          lessThanOrEqualTo(maxWidth + 1e-9),
        );
      }
    });

    test('centerAt：dy = -arcLift（凸弧向屏上方）', () {
      for (final mirrored in [false, true]) {
        final fan = layout(5, mirrored: mirrored);
        for (var i = 0; i < 5; i++) {
          final center = fan.centerAt(i);
          expect(center.dx, closeTo(fan.centerDx(i), 1e-9));
          expect(center.dy, closeTo(-fan.arcLiftAt(i), 1e-9));
        }
      }
    });

    test('零张牌不产生 NaN / 负宽度', () {
      final fan = layout(0);
      expect(fan.totalWidth, 0);
      expect(fan.spacing, HandFanLayout.baseSpacing);
    });
  });

  group('HandFanProfile（3D 手牌扇形）', () {
    // 3D 版把扇形几何从 Widget 里抽成纯 Dart，产物为「设计 px 位姿」，
    // 由 HandFanComponent 乘世界换算落到 HUD 平面上。这里只验几何本身。
    const self = HandFanProfile.selfBase;
    const opp = HandFanProfile.oppSide;

    test('两侧规格与设计稿一致：己方 89×125 / 396.47 盒，对方 62×78 / 300 盒', () {
      expect(self.cardW, 89);
      expect(self.cardH, 125);
      expect(self.centerGap, 54.4);
      expect(self.boxW, closeTo(396.47, 0.01));
      expect(self.boxH, closeTo(160.14, 0.01));
      expect(opp.cardW, closeTo(62.21, 1e-9));
      expect(opp.cardH, closeTo(78.09, 1e-9));
      expect(opp.centerGap, closeTo(37.059, 1e-9));
      expect(opp.boxW, 300);
      expect(opp.boxH, closeTo(176.47, 1e-9));
      // 对方卡背版：5 张 36°（步进 9°）；己方统一基准按 45°/n 取步进。
      expect(opp.spanAngleDeg(5), closeTo(36, 1e-9));
      expect(opp.stepAngleDeg, 9);
      expect(self.spanAngleDeg(6), closeTo(37.5, 1e-9));
      expect(self.stepAngleDeg, 7.5);
    });

    test('6 张用设计稿 648:253 规格：89×125 / 7.5° / 54.4 / 二次下沉', () {
      final p = HandFanProfile.forCount(6);
      expect(p.cardW, 89);
      expect(p.cardH, 125);
      expect(p.stepAngleDeg, 7.5);
      expect(p.centerGap, 54.4);
      expect(p.boxW, closeTo(396.47, 0.01));
      expect(p.boxH, closeTo(160.14, 0.01));
      // 最外张张开 18.75°（6 张合计 37.5°）。
      final outer = p.poseAt(0, 6);
      expect(
        outer.angle,
        closeTo(-18.75 * 3.141592653589793 / 180, 1e-9),
      );
      expect(p.spanAngleDeg(6), closeTo(37.5, 1e-9));
      // 卡心等距 54.4，整排居中对齐盒心。
      expect(
        p.poseAt(5, 6).centerX - p.poseAt(0, 6).centerX,
        closeTo(5 * 54.4, 1e-9),
      );
      expect(
        (p.poseAt(0, 6).centerX + p.poseAt(5, 6).centerX) / 2,
        closeTo(p.boxW / 2, 1e-9),
      );
      // 二次下沉：中间两张几乎不动，两端才明显下沉（设计稿实测
      // 23.8 / 9.1 / 3.2）。
      final tops = List.generate(6, (i) => p.poseAt(i, 6).top);
      expect(tops[2], closeTo(tops[3], 1e-9));
      expect(tops[1], lessThan(tops[0]));
      expect(tops[2], lessThan(tops[1]));
      expect(tops[0] - tops[2], closeTo(20.6, 1.2));
      expect(tops[0] + p.cardH, closeTo(148.6, 1.5));
    });

    test('任意张数都是扇形：总张角 ≤45°、间距不塌、卡不越出盒', () {
      for (var n = 1; n <= 15; n++) {
        final p = HandFanProfile.forCount(n);
        expect(p.spanAngleDeg(n), lessThanOrEqualTo(45.0 + 1e-9));
        final gap = p.gapFor(n);
        expect(gap, greaterThanOrEqualTo(p.minGap));
        // 最外张位姿必须落在盒内（不越出下沿）。
        final outer = p.poseAt(0, n);
        expect(outer.top + p.cardH, lessThanOrEqualTo(p.boxH + 1e-6));
        // 最外张夹角随张数**单调有界**（45° / n 的步进，最多逼近 22.5°），
        // 不会像固定步进那样 10 张就转到 ±34° 炸开。
        expect(p.poseAt(0, n).angle.abs(), lessThan(23 * 3.141592653589793 / 180));
      }
    });

    test('张数只换步进/间距，卡面与弧度统一（不再分 5/6 两版）', () {
      // 所有张数共用 648:253 的卡面与弧线，总张角恒为 37.5°，
      // 步进 = 37.5° / (n − 1)。
      for (final n in [1, 3, 5, 6, 10]) {
        expect(HandFanProfile.forCount(n).cardH, 125);
        expect(HandFanProfile.forCount(n).cardW, 89);
        expect(
          HandFanProfile.forCount(n).stepAngleDeg,
          closeTo(n <= 1 ? 0 : 37.5 / (n - 1), 1e-9),
        );
      }
      expect(HandFanProfile.forCount(5).stepAngleDeg, closeTo(9.375, 1e-9));
      expect(HandFanProfile.forCount(6).stepAngleDeg, 7.5);
      // 对方卡面规格恒定，但角度也按张数均分（不再固定 9° 炸开）。
      expect(HandFanProfile.forCount(6, self: false).cardH, 78.09);
      expect(
        HandFanProfile.forCount(6, self: false).stepAngleDeg,
        closeTo(7.2, 1e-9),
      );
    });

    test('单张牌居中、不旋转、顶边 = arcTop', () {
      final pose = self.poseAt(0, 1);
      expect(pose.centerX, closeTo(self.boxW / 2, 1e-9));
      expect(pose.top, closeTo(self.arcTop, 1e-9));
      expect(pose.angle, closeTo(0, 1e-9));
      expect(pose.width, self.cardW);
      expect(pose.height, self.cardH);
    });

    test('左右对称：奇数张镜像、偶数张居中偏半格', () {
      for (final count in [3, 5, 7]) {
        for (var i = 0; i < count; i++) {
          expect(
            self.poseAt(i, count).centerX - self.boxW / 2,
            closeTo(
              -(self.poseAt(count - 1 - i, count).centerX - self.boxW / 2),
              1e-9,
            ),
          );
        }
      }
    });

    test('越偏离中心越下沉（凸弧向屏上方）', () {
      final poses = List.generate(5, (i) => self.poseAt(i, 5));
      // 中心卡最高（top 最小），两端最低。
      expect(poses[2].top, lessThan(poses[1].top));
      expect(poses[1].top, lessThan(poses[0].top));
      expect(
        poses[1].top - poses[2].top,
        closeTo(self.dropPerStep, 1e-9),
      );
    });

    test('夹角按偏移步进，中心为 0', () {
      final center = self.poseAt(2, 5);
      expect(center.angle, closeTo(0, 1e-9));
      final left1 = self.poseAt(1, 5);
      expect(
        left1.angle,
        closeTo(-self.stepAngleDeg * 3.141592653589793 / 180, 1e-9),
      );
    });

    test('镜像（对方手牌）：下标 0 落在最右且角度反向', () {
      final normal = opp.poseAt(0, 5);
      final mirrored = opp.poseAt(0, 5, mirrored: true);
      expect(normal.centerX, lessThan(opp.boxW / 2));
      expect(mirrored.centerX, greaterThan(opp.boxW / 2));
      expect(mirrored.angle, greaterThan(0));
      // 堆叠顺序也跟着镜像：下标 0 压在最上层。
      expect(opp.stackOrder(5, mirrored: true).first, 0);
      expect(opp.stackOrder(5).first, 4);
    });

    test('抬起态（选中/勾选）额外上浮 activeLift', () {
      final flat = self.poseAt(2, 5);
      final lifted = self.poseAt(2, 5, lifted: true);
      expect(
        flat.top - lifted.top,
        closeTo(HandFanProfile.activeLift, 1e-9),
      );
    });

    test('张数多时间距收窄但不低于 minGap', () {
      for (final count in [1, 3, 5, 8, 12]) {
        final gap = self.gapFor(count);
        expect(gap, lessThanOrEqualTo(self.centerGap));
        expect(gap, greaterThanOrEqualTo(self.minGap));
      }
      var prev = self.gapFor(1);
      for (var count = 2; count <= 12; count++) {
        final gap = self.gapFor(count);
        expect(gap, lessThanOrEqualTo(prev + 1e-9));
        prev = gap;
      }
    });

    test('牌数超过 5 张时总下沉锁在 2 步内，卡底不越出实例盒', () {
      for (final count in [5, 6, 8, 10, 12]) {
        var maxTop = 0.0;
        for (var i = 0; i < count; i++) {
          final top = self.poseAt(i, count).top;
          if (top > maxTop) maxTop = top;
        }
        expect(maxTop + self.cardH, lessThanOrEqualTo(self.boxH + 1e-9));
      }
    });

    test('命中顺序由右往左：最右的卡压在最上层（设计稿实测右压左）', () {
      final order = self.stackOrder(5);
      expect(order.first, 4, reason: '下标 4 是最右，压在最上层');
      expect(order.last, 0);
      expect(order.toSet().length, 5);
    });

    test('零张牌不崩，堆叠顺序为空', () {
      expect(self.stackOrder(0), isEmpty);
      expect(self.gapFor(0), self.centerGap);
    });

    test('不论多少张数都是同一把扇形：总张角与两端角度恒定', () {
      const deg = 3.141592653589793 / 180;
      for (var n = 2; n <= 15; n++) {
        final p = HandFanProfile.forCount(n);
        expect(p.spanAngleDeg(n), closeTo(37.5, 1e-9), reason: 'n=$n 己方');
        expect(
          p.poseAt(0, n).angle,
          closeTo(-18.75 * deg, 1e-9),
          reason: 'n=$n 左端',
        );
        expect(
          p.poseAt(n - 1, n).angle,
          closeTo(18.75 * deg, 1e-9),
          reason: 'n=$n 右端',
        );
        // 相邻夹角等差、左右严格对称。
        for (var i = 1; i < n; i++) {
          expect(
            p.poseAt(i, n).angle - p.poseAt(i - 1, n).angle,
            closeTo(p.stepAngleDeg * deg, 1e-9),
          );
          expect(
            p.poseAt(i, n).angle,
            closeTo(-p.poseAt(n - 1 - i, n).angle, 1e-9),
          );
        }
        final opp = HandFanProfile.forCount(n, self: false);
        expect(opp.spanAngleDeg(n), closeTo(36, 1e-9), reason: 'n=$n 对方');
        expect(opp.cardW, closeTo(62.21, 1e-9));
      }
      // 单张：不旋转，是扇形在 1 张时的退化形态。
      final one = HandFanProfile.forCount(1);
      expect(one.stepAngleDeg, 0);
      expect(one.poseAt(0, 1).angle, 0);
      expect(one.spanAngleDeg(1), 0);
    });
  });

  group('HandFanPose 插值', () {
    test('t=0 / t=1 返回端点原值', () {
      final a = HandFanProfile.selfBase.poseAt(0, 3);
      final b = HandFanProfile.selfBase.poseAt(2, 3);
      expect(HandFanPose.lerp(a, b, 0).centerX, closeTo(a.centerX, 1e-9));
      expect(HandFanPose.lerp(a, b, 1).centerX, closeTo(b.centerX, 1e-9));
    });

    test('t=0.5 取中点（含角度与尺寸）', () {
      final a = HandFanProfile.selfBase.poseAt(0, 3);
      final b = HandFanProfile.selfBase.poseAt(2, 3);
      final mid = HandFanPose.lerp(a, b, 0.5);
      expect(mid.centerX, closeTo((a.centerX + b.centerX) / 2, 1e-9));
      expect(mid.angle, closeTo((a.angle + b.angle) / 2, 1e-9));
      expect(mid.width, closeTo((a.width + b.width) / 2, 1e-9));
      expect(mid.height, closeTo((a.height + b.height) / 2, 1e-9));
    });
  });

  // ── 3D 深度错层：实机两级偏差 ──────────────────────────────────
  // ① z = −dz 与补偿方向相反 → 卡越来越小、挤成一叠；
  // ② 只补卡偏移、漏补父位置 → 整排向右下阶梯下沉、末几张裁出屏幕。
  group('HandFanDepth（3D 深度错层 / 透视补偿）', () {
    const d = HandFanDepth.hudDistance;

    test('任意张数：深度沿 +Z 单调递增、总跨度恒定', () {
      for (var n = 1; n <= 15; n++) {
        expect(HandFanDepth.at(0, n), 0);
        if (n > 1) {
          expect(HandFanDepth.at(n - 1, n), closeTo(HandFanDepth.span, 1e-9));
          for (var i = 1; i < n; i++) {
            expect(
              HandFanDepth.at(i, n),
              greaterThan(HandFanDepth.at(i - 1, n)),
              reason: 'n=$n i=$i：下标越大越近，右压左',
            );
          }
        }
        for (var i = 0; i < n; i++) {
          final dz = HandFanDepth.at(i, n);
          expect(dz, greaterThanOrEqualTo(0));
          expect(dz, lessThan(d * 0.5), reason: '不会贴到相机附近');
          expect(HandFanDepth.scale(i, n), greaterThan(0.5));
        }
      }
    });

    test('透视补偿后屏幕尺寸对所有卡恒定（不再越往右越小）', () {
      for (var n = 1; n <= 15; n++) {
        for (var i = 0; i < n; i++) {
          expect(
            HandFanDepth.screenFactor(i, n),
            closeTo(1 / d, 1e-12),
            reason: 'n=$n i=$i',
          );
        }
      }
    });

    test('父位置一并补偿后屏幕位置恒定（不再向右下阶梯下沉）', () {
      // 手牌盒贴画面底部：fy 是大负值；fx 接近 0（水平居中）。
      const fy = -1.057;
      const fx = 0.0;
      for (var n = 1; n <= 15; n++) {
        for (var i = 0; i < n; i++) {
          const dy = -0.009;
          const dx = 0.28;
          expect(
            HandFanDepth.screenPositionFactor(
              i,
              n,
              parentOffset: fy,
              designOffset: dy,
            ),
            closeTo((fy + dy) / d, 1e-12),
            reason: 'n=$n i=$i 屏幕 y',
          );
          expect(
            HandFanDepth.screenPositionFactor(
              i,
              n,
              parentOffset: fx,
              designOffset: dx,
            ),
            closeTo((fx + dx) / d, 1e-12),
            reason: 'n=$n i=$i 屏幕 x',
          );
        }
      }
    });

    test('漏补父位置确实会让手牌越推越下（回归保护）', () {
      const fy = -1.057;
      for (var i = 1; i < 5; i++) {
        final dz = HandFanDepth.at(i, 5);
        final wrong = fy / (d - dz); // 只写 dx*k，父位置留在原深度
        expect(wrong, lessThan(fy / d));
      }
    });

    test('z 方向写反时补偿确实失效（回归保护）', () {
      for (var n = 2; n <= 15; n++) {
        for (var i = 0; i < n; i++) {
          final dz = HandFanDepth.at(i, n);
          if (dz <= 0) continue;
          final k = HandFanDepth.scale(i, n);
          expect(k / (d + dz), lessThan(1 / d));
        }
      }
    });
  });

  group('HandFanComponent 实际位姿', () {
    const wpp = 0.002;
    const fy = -1.057;
    const d = HandFanDepth.hudDistance;

    HandFanComponent fanOf(int n) {
      final fan = HandFanComponent(
        codes: const [],
        worldPerDesignPx: wpp,
        selfSide: true,
        position: Vector3(0, fy, 0),
      );
      fan.setCodes(List<int>.generate(n, (i) => 1000 + i));
      return fan;
    }

    test('z 沿 +Z 递增，屏幕 y 与设计位姿一致（任意张数）', () {
      final boxH = HandFanProfile.selfBase.boxH;
      for (final n in [1, 2, 5, 6, 10]) {
        final fan = fanOf(n);
        final p = HandFanProfile.forCount(n);
        for (var i = 0; i < n; i++) {
          final c = fan.cardCenter(i)!;
          // Vector3 底层是 float32，容差按 1e-6 取。
          expect(c.z, closeTo(HandFanDepth.at(i, n), 1e-6));
          final pose = p.poseAt(i, n);
          final ly0 = (boxH / 2 - pose.top - pose.height / 2) * wpp;
          final screenY = (fy + c.y) / (d - c.z);
          expect(
            screenY,
            closeTo((fy + ly0) / d, 1e-6),
            reason: 'n=$n i=$i',
          );
        }
      }
    });
  });
}
