import 'package:duel_room1/duel_room_layout.dart';
import 'package:duel_room1/field/widgets/docked_panel_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'dart:ui' show Tristate;

void main() {
  Widget buildSubject() {
    return MaterialApp(
      home: Scaffold(
        body: Stack(
          children: [
            DockedPanelShell(
              title: '测试面板',
              count: 3,
              onClose: () {},
              child: const Placeholder(),
            ),
          ],
        ),
      ),
    );
  }

  group('DockedPanelShell 固定停靠几何', () {
    testWidgets('关闭按钮提供单一明确的 button 语义', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(buildSubject());
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('关闭'), findsOneWidget);
      final node = tester.getSemantics(find.bySemanticsLabel('关闭'));
      expect(node.flagsCollection.isButton, isTrue);
      expect(node.flagsCollection.isEnabled, Tristate.isTrue);
      semantics.dispose();
    });

    testWidgets('桌面基准几何（上/下 141.98、右18、宽520）', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildSubject());
      await tester.pumpAndSettle();

      final pos = tester.widget<Positioned>(
        find
            .ancestor(of: find.text('测试面板'), matching: find.byType(Positioned))
            .first,
      );
      expect(pos.top, closeTo(141.984, 1e-3));
      expect(pos.bottom, closeTo(141.984, 1e-3));
      expect(pos.right, 18);
      expect(pos.width, 520);
    });

    testWidgets('手机横屏 844×390：面板宽度随 scale 收缩且贴右缘不溢出', (tester) async {
      tester.view
        ..physicalSize = const Size(844, 390)
        ..devicePixelRatio = 1;
      addTearDown(() {
        tester.view
          ..resetPhysicalSize()
          ..resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DuelRoomViewport(
              child: Builder(
                builder: (context) => Stack(
                  children: [
                    DockedPanelShell(
                      title: '墓地',
                      count: 12,
                      onClose: () {},
                      child: const Placeholder(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final spec = DuelRoomLayoutSpec.resolve(
        const Size(844, 390),
        EdgeInsets.zero,
      );
      final panel = tester.getRect(
        find.byKey(const ValueKey('docked-panel')),
      );
      expect(panel.width, closeTo(spec.dockedPanelWidth, 0.01));
      expect(panel.right, closeTo(844 - spec.panelGap, 0.01));
      expect(panel.left, greaterThanOrEqualTo(0));
      expect(panel.top, greaterThanOrEqualTo(spec.stageRect.top));
      expect(panel.bottom, lessThanOrEqualTo(spec.stageRect.bottom + 1e-6));
      expect(
        tester.getSize(find.bySemanticsLabel('关闭')),
        const Size.square(44),
      );
      // 手机横屏使用三列。
      expect(spec.dockedGridColumns, 3);
    });

    testWidgets('长标题不溢出且关闭命中区为 44', (tester) async {
      tester.view
        ..physicalSize = const Size(1280, 800)
        ..devicePixelRatio = 1;
      addTearDown(() {
        tester.view
          ..resetPhysicalSize()
          ..resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                DockedPanelShell(
                  title: '非常长的测试面板标题',
                  count: 999,
                  onClose: () {},
                  titleSuffix: const Text('长状态'),
                  child: const Placeholder(),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.bySemanticsLabel('关闭')),
        const Size.square(44),
      );
    });
  });
}
