/// 右上工具栏：交给 [IconButton] 之后，设计稿的尺寸/节距必须原样保留。
///
/// 这里守的是「复用 MD 组件不许改版式」——MD 默认 48dp 热区 + 8 内边距会
/// 把 34 的方块撑成 48、节距从 42 变 56，所以尺寸断言比外观断言更重要。
library;

import 'package:duel_room3/field/widgets/menus/hud_action.dart';
import 'package:duel_room3/field/widgets/menus/hud_top_right_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child) => MaterialApp(
  home: Scaffold(
    body: Align(alignment: Alignment.topRight, child: child),
  ),
);

List<Rect> _boxes(WidgetTester tester) => [
  for (var i = 0; i < tester.widgetList(find.byType(IconButton)).length; i++)
    tester.getRect(find.byType(IconButton).at(i)),
];

void main() {
  group('HudTopRightBar', () {
    testWidgets('尺寸与节距按设计稿：方块 34、间距 8（节距 42）', (tester) async {
      await tester.pumpWidget(
        _wrap(
          HudTopRightBar(
            s: 1,
            actions: [
              for (var i = 0; i < 4; i++)
                HudAction(icon: Icons.menu, tooltip: '动作 $i', onTap: () {}),
            ],
          ),
        ),
      );

      final boxes = _boxes(tester);
      expect(boxes, hasLength(4));
      for (final box in boxes) {
        expect(box.width, closeTo(34, 0.01));
        expect(box.height, closeTo(34, 0.01));
      }
      // 节距 42 = 34 + 8；MD 默认热区没被收掉的话这里会是 56。
      for (var i = 1; i < boxes.length; i++) {
        expect(boxes[i].left - boxes[i - 1].left, closeTo(42, 0.01));
      }
      expect(
        tester.widget<Icon>(find.byType(Icon).first).size,
        closeTo(17, 0.01),
      );
    });

    testWidgets('按 s 等比缩放（s=0.42 时方块约 14.3、节距约 17.6）', (tester) async {
      const s = 0.42;
      await tester.pumpWidget(
        _wrap(
          HudTopRightBar(
            s: s,
            actions: [
              for (var i = 0; i < 4; i++)
                HudAction(icon: Icons.menu, tooltip: '动作 $i', onTap: () {}),
            ],
          ),
        ),
      );

      final boxes = _boxes(tester);
      expect(boxes.first.width, closeTo(34 * s, 0.01));
      expect(boxes[1].left - boxes[0].left, closeTo(42 * s, 0.01));
    });

    testWidgets('传入动作时可点，回调只触发一次', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _wrap(
          HudTopRightBar(
            s: 1,
            actions: [
              HudAction(
                icon: Icons.article_outlined,
                tooltip: '决斗日志',
                onTap: () => taps++,
              ),
            ],
          ),
        ),
      );

      await tester.tap(find.byType(IconButton));
      await tester.pump();
      expect(taps, 1);
    });

    testWidgets('没传动作时四个装饰方块是禁用态（可显示、不可点）', (tester) async {
      await tester.pumpWidget(_wrap(const HudTopRightBar(s: 1, actions: [])));

      final buttons = tester.widgetList<IconButton>(find.byType(IconButton));
      expect(buttons, hasLength(4));
      expect(buttons.every((b) => b.onPressed == null), isTrue);
      // 禁用态仍要画出设计稿的底色，否则工具栏会缺一块。
      expect(
        buttons.first.style?.backgroundColor?.resolve({WidgetState.disabled}),
        const Color(0xFF183D62),
      );
    });

    testWidgets('工具提示走 MD Tooltip', (tester) async {
      await tester.pumpWidget(
        _wrap(
          HudTopRightBar(
            s: 1,
            actions: [HudAction(icon: Icons.menu, tooltip: '菜单', onTap: () {})],
          ),
        ),
      );

      expect(
        find.descendant(
          of: find.byType(IconButton),
          matching: find.byType(Tooltip),
        ),
        findsOneWidget,
      );
    });
  });
}
