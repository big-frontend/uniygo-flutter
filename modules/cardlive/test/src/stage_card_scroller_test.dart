import 'package:cardlive/src/widgets/stage_card_scroller.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final axis in Axis.values) {
    testWidgets('$axis 卡片栏支持鼠标滚轮和鼠标拖动', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 320,
                height: 160,
                child: StageCardScroller(
                  scrollDirection: axis,
                  padding: EdgeInsets.zero,
                  itemCount: 20,
                  separatorBuilder: (_, _) =>
                      const SizedBox(width: 8, height: 8),
                  itemBuilder: (_, i) =>
                      SizedBox(width: 150, height: 70, child: Text('Card $i')),
                ),
              ),
            ),
          ),
        ),
      );
      final scroll = tester.state<ScrollableState>(find.byType(Scrollable));
      final point = tester.getCenter(find.byType(StageCardScroller));
      await tester.sendEventToBinding(
        PointerScrollEvent(position: point, scrollDelta: const Offset(0, 120)),
      );
      await tester.pumpAndSettle();
      expect(scroll.position.pixels, greaterThan(0));
      final before = scroll.position.pixels;
      final mouse = await tester.startGesture(
        point,
        kind: PointerDeviceKind.mouse,
      );
      await mouse.moveBy(
        axis == Axis.horizontal ? const Offset(-100, 0) : const Offset(0, -80),
      );
      await mouse.up();
      await tester.pumpAndSettle();
      expect(scroll.position.pixels, greaterThan(before));
      expect(tester.takeException(), isNull);
    });
  }
}
