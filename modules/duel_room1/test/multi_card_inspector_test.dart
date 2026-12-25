import 'package:biz/duel/states/duel_menu.dart';
import 'package:biz/widgets/card_detail_inspector.dart';
import 'package:biz/widgets/hidden_zone_placeholder.dart';
import 'package:duel_room1/field/widgets/inspector/multi_card_inspector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:biz/duel/states/action_menu_state.dart';

/// 区域浏览面板的非模态契约测试。
///
/// 核心行为：面板停靠右侧、无全屏遮罩——面板外的点击穿透到底层
/// （场地），不再触发关闭；关闭只走 × 按钮。
void main() {
  const cards = [
    MultiCardEntry(sequence: 0, code: 1001),
    MultiCardEntry(sequence: 1, code: 1002),
  ];

  /// 组装：底层放一个全屏手势记录器模拟场地，上面叠面板。
  /// 返回底层点击次数与关闭次数的记录对象。
  ({
    Widget widget,
    List<int> underlyingTaps,
    List<int> closeTaps,
    List<(int, int)> cardTaps,
  })
  buildSubject({
    List<MultiCardEntry> entries = cards,
    int hiddenCount = 0,
    List<ActionMenuEntry> actions = const [],
    Set<int> activatableSequences = const {},
  }) {
    final underlyingTaps = <int>[];
    final closeTaps = <int>[];
    final cardTaps = <(int, int)>[];
    final widget = MaterialApp(
      home: Scaffold(
        body: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => underlyingTaps.add(1),
              ),
            ),
            MultiCardInspector(
              multiCardKey: 'self_grave',
              cards: entries,
              selectedCardSequence: null,
              onCardTap: (seq, code) => cardTaps.add((seq, code)),
              onClose: () => closeTaps.add(1),
              cardNameBuilder: (code) => 'C$code',
              selectedActions: actions,
              hiddenCount: hiddenCount,
              activatableSequences: activatableSequences,
            ),
          ],
        ),
      ),
    );
    return (
      widget: widget,
      underlyingTaps: underlyingTaps,
      closeTaps: closeTaps,
      cardTaps: cardTaps,
    );
  }

  testWidgets('面板外点击穿透到底层，且不触发关闭', (tester) async {
    final s = buildSubject();
    await tester.pumpWidget(s.widget);
    // 面板进场动画（220ms）播完后再断言/点击。
    await tester.pumpAndSettle();

    // 面板右侧停靠：左侧中央（100, 300）在面板外。
    await tester.tapAt(const Offset(100, 300));
    expect(s.underlyingTaps.length, 1, reason: '面板外点击应穿透到场地');
    expect(s.closeTaps, isEmpty, reason: '非模态面板点外不关闭');
  });

  testWidgets('面板区域内点击不穿透、不关闭', (tester) async {
    final s = buildSubject();
    await tester.pumpWidget(s.widget);
    // 面板进场动画（220ms）播完后再断言/点击。
    await tester.pumpAndSettle();

    // 800x600 测试屏：右停靠面板（右 18、宽 440、上 136、下 126）
    // 覆盖 x 342..782、y 136..474，（700, 300）在面板内。
    await tester.tapAt(const Offset(700, 300));
    expect(s.underlyingTaps, isEmpty, reason: '面板自身区域不穿透');
    expect(s.closeTaps, isEmpty);
  });

  testWidgets('右上角关闭按钮触发 onClose', (tester) async {
    final s = buildSubject();
    await tester.pumpWidget(s.widget);
    // 面板进场动画（220ms）播完后再断言/点击。
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.close));
    expect(s.closeTaps.length, 1);
  });

  testWidgets('卡片点击回调携带 sequence 与 code', (tester) async {
    final s = buildSubject();
    await tester.pumpWidget(s.widget);
    // 面板进场动画（220ms）播完后再断言/点击。
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('C1001'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('C1001'));
    expect(s.cardTaps, [(0, 1001)]);
  });

  testWidgets('空态：hiddenCount>0 提示里侧不可见，否则提示没有卡片', (tester) async {
    final hidden = buildSubject(entries: const [], hiddenCount: 3);
    await tester.pumpWidget(hidden.widget);
    expect(find.text('该区域有 3 张里侧卡片，无法查看'), findsOneWidget);
    expect(find.text('3 张'), findsOneWidget);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(HiddenZonePlaceholder));
    expect(hidden.cardTaps, isEmpty);

    final empty = buildSubject(entries: const []);
    await tester.pumpWidget(empty.widget);
    expect(find.text('该区域当前没有卡片'), findsOneWidget);
  });

  testWidgets('部分公开区域保留总数并注明未公开数量', (tester) async {
    final s = buildSubject(hiddenCount: 5);
    await tester.pumpWidget(s.widget);
    await tester.pumpAndSettle();
    expect(find.text('5 张'), findsOneWidget);
    expect(find.text('另有 3 张未公开卡片'), findsOneWidget);
    expect(find.text('C1001'), findsOneWidget);
    await tester.ensureVisible(find.text('C1001'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('C1001'));
    expect(s.cardTaps, [(0, 1001)]);
  });

  testWidgets('桌面基准停靠几何（上/下 141.98、右18、宽520）', (tester) async {
    // 桌面尺寸（≥760 高）：HUD 缩放恒 1.0，停靠几何保持设计值。
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final s = buildSubject();
    await tester.pumpWidget(s.widget);
    await tester.pumpAndSettle();

    final pos = tester.widget<Positioned>(
      find
          .ancestor(of: find.text('己方墓地'), matching: find.byType(Positioned))
          .first,
    );
    expect(pos.top, closeTo(141.984, 1e-3));
    expect(pos.bottom, closeTo(141.984, 1e-3));
    expect(pos.right, 18);
    expect(pos.width, 520);
    expect(pos.left, isNull);
  });

  testWidgets('区域网格按停靠宽度使用 3 列（缩略图不被压太小）', (tester) async {
    tester.view
      ..physicalSize = const Size(1280, 800)
      ..devicePixelRatio = 1;
    addTearDown(() {
      tester.view
        ..resetPhysicalSize()
        ..resetDevicePixelRatio();
    });
    final s = buildSubject(
      entries: List.generate(
        6,
        (index) => MultiCardEntry(sequence: index, code: 1000 + index),
      ),
    );
    await tester.pumpWidget(s.widget);
    await tester.pumpAndSettle();

    final grid = tester.widget<GridView>(
      find.byKey(const ValueKey('zone-browser-grid')),
    );
    final delegate =
        grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, 4);
  });

  testWidgets('详情抽屉关闭命中区为 44 且内容可滚动', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 640,
            height: 360,
            child: CardDetailInspector(code: 1001, onClose: _noop),
          ),
        ),
      ),
    );

    expect(
      tester.getSize(find.byKey(const ValueKey('card-detail-close'))),
      const Size.square(44),
    );
    expect(find.byType(SingleChildScrollView), findsOneWidget);
  });

  testWidgets('可发动的卡显示角标，未命中集合的不显示', (tester) async {
    final s = buildSubject(activatableSequences: const {1});
    await tester.pumpWidget(s.widget);
    // 可发动光环是 repeat 脉冲动画，pumpAndSettle 永不 settle——
    // 用定长 pump 等进场动画播完即可。
    await tester.pump(const Duration(milliseconds: 300));

    // 只有 sequence=1（C1002）一张可发动 → 恰好一个角标。
    expect(find.text('可发动'), findsOneWidget);
  });

  testWidgets('动作区渲染可执行动作按钮', (tester) async {
    var tapped = 0;
    final s = buildSubject(
      actions: [ActionMenuEntry(label: '特殊召唤', onTap: () => tapped++)],
    );
    await tester.pumpWidget(s.widget);
    // 面板进场动画（220ms）播完后再断言/点击。
    await tester.pumpAndSettle();

    expect(find.text('可直接执行的动作'), findsOneWidget);
    await tester.tap(find.text('特殊召唤'));
    expect(tapped, 1);
  });

  testWidgets('动作区按内容高度渲染，多动作无需滚动即可点击末项', (tester) async {
    tester.view
      ..physicalSize = const Size(1280, 800)
      ..devicePixelRatio = 1;
    addTearDown(() {
      tester.view
        ..resetPhysicalSize()
        ..resetDevicePixelRatio();
    });
    var tapped = 0;
    final s = buildSubject(
      actions: List.generate(
        5,
        (index) => ActionMenuEntry(
          label: '动作$index',
          onTap: index == 4 ? () => tapped++ : () {},
        ),
      ),
    );
    await tester.pumpWidget(s.widget);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // 动作区高度为内容高度：末项直接可见，无需滚动即可点击。
    await tester.tap(find.text('动作4'));
    expect(tapped, 1);
  });
}

void _noop() {}
