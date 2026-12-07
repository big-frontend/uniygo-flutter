/// F03 阶段横幅的版式与动效时间轴测试。
///
/// 设计稿 `03 动效时间轴` 第 01 行给的是 **in 300 / hold 1000 / out 300 ms**、
/// `easeInOutCubic`、**右→左**。这四条里「时长」和「方向」都可以用几何量
/// 客观断言，所以这里不比对像素，只测「某个时刻横幅该在哪」：
///
/// - 起播瞬间：停在屏幕右侧之外（`travel` = 1.83 个横幅宽）
/// - +300ms：正好回到居中静止位
/// - +300..1300ms：一直不动（hold）
/// - +1300..1600ms：继续向左滑出屏幕
///
/// 画布固定 800×600，`s = 600/900`，所有期望值都由 [PhaseBanner] 的
/// 公开常量推出，改常量时测试会自动跟着走。
library;

import 'package:duel_room3/field/widgets/phase_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:duelink/duelink.dart' show DuelPhase;
import 'package:duel_room3/field/components/phase_rail/phase_rail_geometry.dart';

const Size _screen = Size(800, 600);

Widget _host(DuelPhase phase) => MaterialApp(
  home: Scaffold(
    body: Stack(children: [PhaseBanner(phase: phase)]),
  ),
);

void main() {
  final s = _screen.height / PhaseBanner.designHeight;
  final bannerW = PhaseBanner.bannerWidth * s;
  final bannerH = PhaseBanner.bannerHeight * s;
  final restLeft = (_screen.width - bannerW) / 2;

  /// 标题（`BATTLE PHASE`）的左边界 = 横幅左边界 + 106 设计 px。
  double titleLeft(WidgetTester tester) =>
      tester.getTopLeft(find.text('BATTLE PHASE')).dx;

  double titleTop(WidgetTester tester) =>
      tester.getTopLeft(find.text('BATTLE PHASE')).dy;

  testWidgets('版式：横幅 602×90、顶边 385、标题内缩 (106,23)', (tester) async {
    await tester.pumpWidget(_host(DuelPhase.bp));
    await tester.pump();
    // 停在 hold 区间中段再量，避免量到动画帧。
    await tester.pump(const Duration(milliseconds: 400));

    expect(tester.getSize(find.byType(Opacity)), Size(bannerW, bannerH));
    expect(titleTop(tester), closeTo((PhaseBanner.bannerTop + 23) * s, 0.5));
    expect(titleLeft(tester), closeTo(restLeft + 106 * s, 0.5));

    await tester.pump(PhaseBanner.duration);
  });

  testWidgets('入场：起点在屏幕右侧外，300ms 后回到居中位', (tester) async {
    await tester.pumpWidget(_host(DuelPhase.bp));
    await tester.pump();

    // 起播瞬间整块在屏幕右边之外。
    expect(titleLeft(tester), greaterThan(_screen.width));

    // 入场中段：已经在往左走，但还没到静止位。
    await tester.pump(const Duration(milliseconds: 150));
    final mid = titleLeft(tester);
    expect(mid, lessThan(restLeft + bannerW * PhaseBanner.travel));
    expect(mid, greaterThan(restLeft + 106 * s));

    await tester.pump(const Duration(milliseconds: 150));
    expect(titleLeft(tester), closeTo(restLeft + 106 * s, 0.5));

    await tester.pump(PhaseBanner.duration);
  });

  testWidgets('停留：hold 1000ms 内位置不变', (tester) async {
    await tester.pumpWidget(_host(DuelPhase.bp));
    await tester.pump();
    await tester.pump(Duration(milliseconds: PhaseBanner.inMs));

    final atHold = titleLeft(tester);
    await tester.pump(const Duration(milliseconds: 500));
    expect(titleLeft(tester), closeTo(atHold, 0.01));
    await tester.pump(const Duration(milliseconds: 400));
    expect(titleLeft(tester), closeTo(atHold, 0.01));

    await tester.pump(PhaseBanner.duration);
  });

  testWidgets('出场：out 300ms 后离开屏幕左侧，播完即卸载', (tester) async {
    await tester.pumpWidget(_host(DuelPhase.bp));
    await tester.pump();
    // 走完 in + hold，停在出场起点。
    await tester.pump(
      Duration(milliseconds: PhaseBanner.inMs + PhaseBanner.holdMs),
    );
    expect(titleLeft(tester), closeTo(restLeft + 106 * s, 0.5));

    await tester.pump(const Duration(milliseconds: 150));
    expect(titleLeft(tester), lessThan(restLeft + 106 * s));

    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('BATTLE PHASE'), findsNothing);
  });

  testWidgets('换阶段：重播并换成新阶段文案', (tester) async {
    await tester.pumpWidget(_host(DuelPhase.bp));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('BATTLE PHASE'), findsOneWidget);

    await tester.pumpWidget(_host(DuelPhase.dp));
    await tester.pump();

    // 回到屏幕右侧重新入场，文案已换成新阶段。
    expect(find.text('BATTLE PHASE'), findsNothing);
    expect(find.text('DRAW PHASE'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('DRAW PHASE')).dx,
      greaterThan(_screen.width),
    );

    await tester.pump(PhaseBanner.duration);
  });

  testWidgets('六个阶段的缩写与英文全称都能渲染', (tester) async {
    // 文案内联在 PhaseBanner 里，这里按设计稿逐项断言。
    const english = {
      DuelPhase.dp: 'DRAW PHASE',
      DuelPhase.sp: 'STANDBY PHASE',
      DuelPhase.m1: 'MAIN PHASE 1',
      DuelPhase.bp: 'BATTLE PHASE',
      DuelPhase.m2: 'MAIN PHASE 2',
      DuelPhase.ep: 'END PHASE',
    };
    const codes = {
      DuelPhase.dp: 'DP',
      DuelPhase.sp: 'SP',
      DuelPhase.m1: 'M1',
      DuelPhase.bp: 'BP',
      DuelPhase.m2: 'M2',
      DuelPhase.ep: 'EP',
    };
    for (final phase in PhaseRailGeometry.phases) {
      await tester.pumpWidget(_host(phase));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text(english[phase]!), findsOneWidget);
      expect(find.text(codes[phase]!), findsNWidgets(2));
      for (final other in PhaseRailGeometry.phases) {
        expect(find.text(codes[other]!), findsWidgets);
      }

      await tester.pump(PhaseBanner.duration);
    }
  });
}
