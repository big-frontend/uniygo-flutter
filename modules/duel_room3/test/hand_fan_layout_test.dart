import 'package:biz/widgets/card_image.dart';
import 'package:duel_room3/field/models/hand_fan_layout.dart';
import 'package:duel_room3/field/models/hand_fan_spec.dart';
import 'package:duel_room3/field/widgets/hand_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 设计稿《03 动效时间轴》第 09 行「手牌扇形重排 320ms」的几何单测。
void main() {
  const maxWidth = 620.0;

  HandFanLayout layout(int count, {double width = maxWidth}) =>
      HandFanLayout(count: count, maxWidth: width);

  group('HandFanLayout 扇形几何', () {
    test('单张牌居中，水平偏移为 0', () {
      final fan = layout(1);
      expect(fan.centerDx(0), closeTo(0, 1e-9));
      expect(fan.leftOf(0), closeTo((maxWidth - 64) / 2, 1e-9));
    });

    test('对称性：奇数张左右镜像', () {
      final fan = layout(5);
      expect(fan.centerDx(0), closeTo(-fan.centerDx(4), 1e-9));
      expect(fan.centerDx(1), closeTo(-fan.centerDx(3), 1e-9));
      expect(fan.centerDx(2), closeTo(0, 1e-9));
      expect(fan.arcLiftAt(0), closeTo(fan.arcLiftAt(4), 1e-9));
      expect(fan.angleAt(0), closeTo(-fan.angleAt(4), 1e-9));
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

    test('凸弧：中心最高（arcLift），向两端单调递减到 0', () {
      final fan = layout(7);
      final lifts = [for (var i = 0; i < 7; i++) fan.arcLiftAt(i)];
      expect(lifts[3], closeTo(HandFanLayout.arcLift, 1e-9));
      expect(lifts[0], closeTo(0, 1e-9));
      expect(lifts[6], closeTo(0, 1e-9));
      for (var i = 1; i <= 3; i++) {
        expect(lifts[i], greaterThan(lifts[i - 1]));
        expect(lifts[6 - i], greaterThan(lifts[6 - i + 1]));
      }
    });

    test('单张 / 两张时凸弧不产生负偏移', () {
      expect(layout(1).arcLiftAt(0), closeTo(HandFanLayout.arcLift, 1e-9));
      final fan = layout(2);
      for (var i = 0; i < 2; i++) {
        expect(fan.arcLiftAt(i), greaterThanOrEqualTo(0));
        expect(fan.arcLiftAt(i), lessThanOrEqualTo(HandFanLayout.arcLift));
      }
    });

    test('旋转角关于中心反对称', () {
      for (final count in <int>[2, 3, 6, 9]) {
        final fan = layout(count);
        for (var i = 0; i < count; i++) {
          expect(
            fan.angleAt(i),
            closeTo(-fan.angleAt(count - 1 - i), 1e-9),
            reason: 'count=$count i=$i',
          );
        }
        if (count.isOdd) {
          expect(fan.angleAt(count ~/ 2), closeTo(0, 1e-9));
        }
      }
    });

    test('leftOf 保持卡心与可用宽度中心对齐', () {
      for (final count in <int>[1, 2, 5, 13, 30]) {
        final fan = layout(count);
        for (var i = 0; i < count; i++) {
          expect(
            fan.leftOf(i) + HandFanLayout.cardWidth / 2,
            closeTo(maxWidth / 2 + fan.centerDx(i), 1e-9),
            reason: 'count=$count i=$i',
          );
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

    test('centerAt 与 centerDx / arcLiftAt 一致（凸弧朝上为负 y）', () {
      final fan = layout(5);
      for (var i = 0; i < 5; i++) {
        final center = fan.centerAt(i);
        expect(center.dx, closeTo(fan.centerDx(i), 1e-9));
        expect(center.dy, closeTo(-fan.arcLiftAt(i), 1e-9));
      }
    });

    test('零张牌不产生 NaN / 负宽度', () {
      final fan = layout(0);
      expect(fan.totalWidth, 0);
      expect(fan.spacing, HandFanLayout.baseSpacing);
    });
  });

  group('HandBar 320ms 重排', () {
    Widget host(List<int> cards, {double scale = 1.0}) => MaterialApp(
      home: Scaffold(
        body: Center(
          child: HandBar(
            cards: cards,
            selectedSequence: null,
            selectableSequences: const {},
            checkedSequences: const {},
            scale: scale,
            onCardTap: (_, _) {},
          ),
        ),
      ),
    );

    testWidgets('增删牌时滑动重排：离场卡淡出 320ms 后卸载', (tester) async {
      await tester.pumpWidget(host(const [1, 2, 3]));
      expect(find.byType(CardImage), findsNWidgets(3));

      // 抽牌：新卡入场，原有卡滑动
      await tester.pumpWidget(host(const [1, 2, 3, 4]));
      await tester.pump(const Duration(milliseconds: 160));
      expect(find.byType(CardImage), findsNWidgets(4));
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);

      // 弃牌：离场卡先淡出，再移除
      await tester.pumpWidget(host(const [1, 2, 3]));
      expect(find.byType(CardImage), findsNWidgets(4));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(CardImage), findsNWidgets(3));

      // 手牌清空
      await tester.pumpWidget(host(const []));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(CardImage), findsNWidgets(0));
      expect(tester.takeException(), isNull);
    });

    testWidgets('重复卡号切洗不抛异常（贪心身份匹配）', (tester) async {
      await tester.pumpWidget(host(const [1, 1, 2, 2, 3]));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(host(const [2, 1, 3, 1, 2]));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(CardImage), findsNWidgets(5));
      expect(tester.takeException(), isNull);
    });

    testWidgets('320ms easeInOutCubic：160ms 时恰好滑到起止的中点', (tester) async {
      /// 按建树顺序取每张卡的左边距（无离场卡时即手牌顺序）。
      List<double> lefts() => tester
          .widgetList<Positioned>(
            find.descendant(
              of: find.byType(HandBar),
              matching: find.byType(Positioned),
            ),
          )
          .map((p) => p.left!)
          .toList();

      await tester.pumpWidget(host(const [11, 22, 33]));
      final before = lefts();
      expect(before, hasLength(3));

      // 抽到第 4 张：3 张老卡各自左移让位，新卡淡入
      await tester.pumpWidget(host(const [11, 22, 33, 44]));
      await tester.pump(const Duration(milliseconds: 160));
      final mid = lefts();
      expect(mid, hasLength(4));
      // 新卡半程透明度 0.5（淡入），老卡始终不透明
      final midOpacities = tester
          .widgetList<Opacity>(
            find.descendant(
              of: find.byType(HandBar),
              matching: find.byType(Opacity),
            ),
          )
          .map((o) => o.opacity)
          .toList();
      expect(midOpacities.where((v) => v > 0 && v < 1), isNotEmpty);
      expect(midOpacities, contains(1.0));

      await tester.pump(const Duration(milliseconds: 140)); // 累计 300ms
      final nearEnd = lefts();

      await tester.pump(const Duration(milliseconds: 60)); // 累计 360ms
      final after = lefts();
      expect(after, hasLength(4));

      // 老卡确实动了（不是原地不动，也不是立刻瞬移）
      expect(after[0], isNot(closeTo(before[0], 1)));
      for (var i = 0; i < 3; i++) {
        // 半程在起止之间，且接近中点（Curves.easeInOutCubic 在 0.5 处
        // 略小于 0.5，故留 2px 余量而不是严格相等）
        expect(mid[i], closeTo((before[i] + after[i]) / 2, 2));
        // 300ms 时还没到位 → 时长确实是 320ms 而不是更短
        expect((nearEnd[i] - after[i]).abs(), greaterThan(0.05));
      }
    });

    testWidgets('排列宽度恒为 620：卡数变化时整排不横向弹动', (tester) async {
      double barWidth() => tester
          .getSize(
            find
                .descendant(
                  of: find.byType(HandBar),
                  matching: find.byType(SizedBox),
                )
                .first,
          )
          .width;
      await tester.pumpWidget(host(const [7]));
      final one = barWidth();
      await tester.pumpWidget(host(const [7, 8, 9, 10, 11, 12, 13]));
      await tester.pump(const Duration(milliseconds: 400));
      expect(barWidth(), closeTo(one, 1e-9));
      expect(one, closeTo(620, 1e-9));
    });

    testWidgets('scale：卡面与排布区等比收（设计 620 × 88×118 × s）', (tester) async {
      await tester.pumpWidget(host(const [7], scale: 0.42));

      // 单张卡落在扇形中心，尺寸就是设计稿的卡面 88×118（所有卡一致）。
      // 取卡壳本身（CardImage 在内侧还会被 fit 撑开，量不准）。
      final card = tester.getRect(
        find
            .descendant(
              of: find.byType(HandBar),
              matching: find.byType(AnimatedContainer),
            )
            .first,
      );
      expect(card.width, closeTo(HandFanSpec.cardW * 0.42, 0.01));
      expect(card.height, closeTo(HandFanSpec.cardH * 0.42, 0.01));

      // 排布区宽度跟着收：不再是 620 逻辑 px
      final bar = tester.getSize(
        find
            .descendant(
              of: find.byType(HandBar),
              matching: find.byType(SizedBox),
            )
            .first,
      );
      expect(bar.width, closeTo(620 * 0.42, 0.01));
      // 高度 = 扇形实例盒 159（中心卡顶 → 最外侧卡底角）× s
      expect(bar.height, closeTo(HandFanSpec.boxH * 0.42, 0.01));
    });

    testWidgets('scale 变化（横竖屏切换）触发重排且不抛异常', (tester) async {
      await tester.pumpWidget(host(const [1, 2, 3]));
      final before = tester
          .getRect(
            find
                .descendant(
                  of: find.byType(HandBar),
                  matching: find.byType(AnimatedContainer),
                )
                .first,
          )
          .width;
      await tester.pumpWidget(host(const [1, 2, 3], scale: 0.42));
      // 重排动画 320ms，卡面自己的 AnimatedContainer 还要再走 160ms——
      // 单帧 pump 只会把 lerp 推到终点，隐式动画才刚起步。
      await tester.pumpAndSettle();
      final after = tester
          .getRect(
            find
                .descendant(
                  of: find.byType(HandBar),
                  matching: find.byType(AnimatedContainer),
                )
                .first,
          )
          .width;
      expect(after, closeTo(before * 0.42, 0.01));
      expect(tester.takeException(), isNull);
    });
  });
}
