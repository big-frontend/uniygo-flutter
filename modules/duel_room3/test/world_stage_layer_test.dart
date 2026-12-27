import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:duel_room3/field/models/duel_stage.dart';
import 'package:duel_room3/field/models/table_projection.dart';

void main() {
  testWidgets('桌面透视后的工具点击坐标反算正确', (tester) async {
    var taps = 0;
    const size = Size(844, 390);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              WorldStageLayer(
                world: Offset.zero & size,
                position: DuelStage.railOrigin,
                worldSize: const Size(.56, 2.60),
                designSize: const Size(75, 268),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => taps++,
                  child: const ColoredBox(color: Colors.blue),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final point =
        size.center(Offset.zero) +
        MatrixUtils.transformPoint(
          TableProjection.plane(size, .025),
          (DuelStage.railOrigin + const Offset(.28, 1.30)) *
              TableProjection.unit,
        );
    await tester.tapAt(point);
    expect(taps, 1);
  });
}
