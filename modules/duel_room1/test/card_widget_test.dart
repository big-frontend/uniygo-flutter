/// CardWidget（2D 卡片控件）的契约测试。
///
/// 卡片长什么样只在这一处：明牌画卡图、里侧画卡背、选中描边、
/// 连锁/提醒/数量角标与点击回调。这里锁住这些对外行为，避免后续
/// 各面板再各自拼一套卡片外观。
library;

import 'package:duel_room1/field/widgets/card/card_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child) {
  return MaterialApp(
    home: Scaffold(body: Center(child: child)),
  );
}

/// 统计带指定描边色的 DecoratedBox 数量（选中/可选中描边）。
int _ringCount(WidgetTester tester, Color color) {
  return tester.widgetList<DecoratedBox>(find.byType(DecoratedBox)).where((
    widget,
  ) {
    final decoration = widget.decoration;
    if (decoration is! BoxDecoration) return false;
    final border = decoration.border;
    return border is Border && border.top.color == color;
  }).length;
}

void main() {
  testWidgets('默认按真卡比例 59:86 布局', (tester) async {
    await tester.pumpWidget(_host(const CardWidget(code: 1001, width: 100)));

    final size = tester.getSize(find.byType(CardWidget));
    expect(size.width, 100);
    expect(size.height, closeTo(100 * 86 / 59, 0.001));
  });

  testWidgets('显式高度优先于默认比例', (tester) async {
    await tester.pumpWidget(
      _host(const CardWidget(code: 1001, width: 100, height: 120)),
    );

    expect(tester.getSize(find.byType(CardWidget)), const Size(100, 120));
  });

  testWidgets('明牌画卡图，里侧画卡背且不加载卡图', (tester) async {
    await tester.pumpWidget(_host(const CardWidget(code: 1001)));
    expect(find.byType(CardBackface), findsNothing);

    await tester.pumpWidget(
      _host(const CardWidget(code: 1001, faceDown: true)),
    );
    expect(find.byType(CardBackface), findsOneWidget);
  });

  testWidgets('选中/可选中态绘制青色描边，未被选中时无描边', (tester) async {
    const cyan = Color(0xFF00F0FF);

    await tester.pumpWidget(_host(const CardWidget(code: 1001)));
    expect(_ringCount(tester, cyan), 0);

    await tester.pumpWidget(
      _host(const CardWidget(code: 1001, selectable: true)),
    );
    expect(
      _ringCount(tester, cyan.withValues(alpha: 0.55)),
      1,
      reason: '可选中态是弱一档的青色描边',
    );

    await tester.pumpWidget(
      _host(const CardWidget(code: 1001, selected: true)),
    );
    expect(_ringCount(tester, cyan), 1);

    // 外部描边色（如可发动金色）优先级最高。
    const gold = Color(0xFFFFD700);
    await tester.pumpWidget(
      _host(const CardWidget(code: 1001, selected: true, borderColor: gold)),
    );
    expect(_ringCount(tester, gold), 1);
    expect(_ringCount(tester, cyan), 0);
  });

  testWidgets('连锁序号 / 提醒红点 / 数量角标分别渲染', (tester) async {
    await tester.pumpWidget(
      _host(
        const CardWidget(code: 1001, chainSequence: 2, alert: true, count: 7),
      ),
    );

    expect(find.text('CL2'), findsOneWidget);
    expect(find.byType(CardAlertDot), findsOneWidget);
    expect(find.text('7'), findsOneWidget);

    // 数量超过 99 时压缩为 99+。
    await tester.pumpWidget(_host(const CardWidget(code: 1001, count: 120)));
    expect(find.text('99+'), findsOneWidget);
  });

  testWidgets('数量为 null 时不渲染数量角标', (tester) async {
    await tester.pumpWidget(_host(const CardWidget(code: 1001)));
    expect(find.byType(CardBadge), findsNothing);
  });

  testWidgets('点击回调只在提供时挂载', (tester) async {
    var taps = 0;
    await tester.pumpWidget(_host(CardWidget(code: 1001, onTap: () => taps++)));
    await tester.tap(find.byType(CardWidget));
    expect(taps, 1);

    await tester.pumpWidget(_host(const CardWidget(code: 1001)));
    await tester.tap(find.byType(CardWidget));
    expect(taps, 1, reason: '没有 onTap 时点击不应触发任何回调');
  });
}
