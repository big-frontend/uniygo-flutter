/// 阶段横幅的动效时间轴与文案测试。
///
/// 设计稿 `03 动效时间轴` 第 01 行给的是 in 300 / hold 1000 / out 300 ms、
/// `easeInOutCubic`、右→左滑入滑出。这四条与视觉无关，全部保留断言：
///
/// - 起播瞬间：停在屏幕右侧之外
/// - +300ms：回到居中静止位
/// - +300..1300ms：不动（hold）
/// - +1300..1600ms：继续向左滑出
///
/// 视觉已简化为「阶段代号 + 阶段英文名」两行，因此不再断言 F03 的
/// 横幅尺寸、标题内缩与阶段序列轴。
library;

import 'package:duel_room3/field/widgets/phase_banner.dart';
import 'package:duelink/duelink.dart' show DuelPhase;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const Size _screen = Size(800, 600);

Widget _host(DuelPhase phase) => MaterialApp(
  home: Scaffold(
    body: Stack(children: [PhaseBanner(phase: phase)]),
  ),
);

void main() {
  final s = _screen.height / PhaseBanner.designHeight;
  final bannerW = PhaseBanner.bannerWidth * s;
  final restLeft = (_screen.width - bannerW) / 2;

  /// 标题在横幅内的水平内缩（简化版为 24 设计 px 的左右内距 + 居中）。
  double titleLeft(WidgetTester tester) =>
      tester.getTopLeft(find.text('BATTLE PHASE')).dx;

  testWidgets('入场：起点在屏幕右侧外，300ms 后回到居中位', (tester) async {
    await tester.pumpWidget(_host(DuelPhase.bp));
    await tester.pump();

    expect(titleLeft(tester), greaterThan(_screen.width));

    await tester.pump(const Duration(milliseconds: 150));
    final mid = titleLeft(tester);
    expect(mid, lessThan(restLeft + bannerW * PhaseBanner.travel));
    expect(mid, greaterThan(restLeft));

    await tester.pump(const Duration(milliseconds: 150));
    expect(titleLeft(tester), lessThan(_screen.width));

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
    await tester.pump(
      Duration(milliseconds: PhaseBanner.inMs + PhaseBanner.holdMs),
    );
    final restAt = titleLeft(tester);

    await tester.pump(const Duration(milliseconds: 150));
    expect(titleLeft(tester), lessThan(restAt));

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

    expect(find.text('BATTLE PHASE'), findsNothing);
    expect(find.text('DRAW PHASE'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('DRAW PHASE')).dx,
      greaterThan(_screen.width),
    );

    await tester.pump(PhaseBanner.duration);
  });

  testWidgets('六个阶段的缩写与英文全称都能渲染', (tester) async {
    const cases = {
      DuelPhase.dp: ('DP', 'DRAW PHASE'),
      DuelPhase.sp: ('SP', 'STANDBY PHASE'),
      DuelPhase.m1: ('M1', 'MAIN PHASE 1'),
      DuelPhase.bp: ('BP', 'BATTLE PHASE'),
      DuelPhase.m2: ('M2', 'MAIN PHASE 2'),
      DuelPhase.ep: ('EP', 'END PHASE'),
    };
    for (final entry in cases.entries) {
      await tester.pumpWidget(_host(entry.key));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text(entry.value.$1), findsOneWidget);
      expect(find.text(entry.value.$2), findsOneWidget);

      await tester.pump(PhaseBanner.duration);
    }
  });
}
