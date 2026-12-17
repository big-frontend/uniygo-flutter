import 'package:biz/duel/states/duel_notice.dart';
import 'package:biz/widgets/notice_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child) => MaterialApp(
  home: Scaffold(body: Center(child: child)),
);

void main() {
  group('NoticeToast', () {
    testWidgets('notice 为 null 时渲染空盒子', (tester) async {
      await tester.pumpWidget(_wrap(const NoticeToast(scale: 1, notice: null)));
      expect(find.byType(Container), findsNothing);
      expect(find.text('错过时点'), findsNothing);
    });

    testWidgets('显示文案并按 kind 取语义色，且不拦截点击', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const NoticeToast(
            scale: 1,
            notice: DuelNotice(
              id: 1,
              text: '错过时点',
              kind: DuelNoticeKind.warning,
            ),
          ),
        ),
      );
      expect(find.text('错过时点'), findsOneWidget);
      final container = tester.widget<Container>(find.byType(Container));
      final decoration = container.decoration! as BoxDecoration;
      expect(decoration.color, const Color(0xE60B0A1C));
      expect(
        (decoration.border! as Border).top.color,
        const Color(0xFFFF2D95).withValues(alpha: 0.65),
      );
      final icon = tester.widget<Icon>(find.byIcon(Icons.campaign_outlined));
      expect(icon.color, const Color(0xFFFF2D95));
      expect(find.byType(IgnorePointer), findsWidgets);
    });

    testWidgets('scale 等比缩放尺寸、图标和字号', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const NoticeToast(
            scale: 0.5,
            notice: DuelNotice(
              id: 2,
              text: '连锁处理完成',
              kind: DuelNoticeKind.success,
            ),
          ),
        ),
      );
      final container = tester.widget<Container>(find.byType(Container));
      expect(container.constraints!.maxWidth, 280);
      final icon = tester.widget<Icon>(find.byIcon(Icons.campaign_outlined));
      expect(icon.color, const Color(0xFFB4FF39));
      expect(icon.size, 8);
      final text = tester.widget<Text>(find.text('连锁处理完成'));
      expect(text.style!.fontSize, 6);
    });
  });
}
