import 'package:biz/duel/field/card_confirm_provider.dart';
import 'package:biz/duel/states/card_confirm_state.dart';
import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/duel/states/duel_board_state.dart';
import 'package:biz/duel/field/duel_card_info_provider.dart';
import 'package:biz/duel/states/duel_card_info_state.dart';
import 'package:biz/duel/field/field_overlay_provider.dart';
import 'package:duel_room1/field/widgets/confirm/confirm_floating_card.dart';
import 'package:duel_room1/field/widgets/confirm/duel_confirm_dialog.dart';
import 'package:duel_room1/layout/duel_room_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resource_data/card_info.dart' as pkg;

void main() {
  const safeRect = Rect.fromLTWH(44, 10, 575, 344);

  group('clampFloatingCardRect', () {
    test('夹紧负坐标与左上边缘', () {
      expect(
        clampFloatingCardRect(
          const Rect.fromLTWH(-200, -100, 150, 230),
          safeRect,
        ),
        const Rect.fromLTWH(44, 10, 150, 230),
      );
    });

    test('夹紧右下边缘', () {
      expect(
        clampFloatingCardRect(
          const Rect.fromLTWH(600, 300, 150, 230),
          safeRect,
        ),
        const Rect.fromLTWH(469, 124, 150, 230),
      );
    });

    test('分别夹紧右上与左下边缘', () {
      expect(
        clampFloatingCardRect(
          const Rect.fromLTWH(700, -100, 150, 230),
          safeRect,
        ),
        const Rect.fromLTWH(469, 10, 150, 230),
      );
      expect(
        clampFloatingCardRect(
          const Rect.fromLTWH(-200, 400, 150, 230),
          safeRect,
        ),
        const Rect.fromLTWH(44, 124, 150, 230),
      );
    });

    test('过大浮卡缩到安全区', () {
      expect(
        clampFloatingCardRect(const Rect.fromLTWH(0, 0, 900, 500), safeRect),
        safeRect,
      );
    });
  });

  test('真实 provider 保留 zone 与 confirm，关闭详情后可恢复', () {
    final container = ProviderContainer(
      overrides: [
        fieldOverlayProvider.overrideWith(FieldOverlayNotifier.new),
        cardConfirmProvider.overrideWith(CardConfirmNotifier.new),
      ],
    );
    addTearDown(container.dispose);
    final overlay = container.read(fieldOverlayProvider.notifier);
    final confirm = container.read(cardConfirmProvider.notifier);

    overlay.openMultiCardInspector('self_grave');
    confirm.showConfirmPanel(title: '确认卡', codes: const [1001]);
    overlay.applyInspect(1001, null, preserveMultiCardInspector: true);

    expect(container.read(fieldOverlayProvider).showInspector, isTrue);
    expect(
      container.read(fieldOverlayProvider).openMultiCardKey,
      'self_grave',
    );
    expect(container.read(cardConfirmProvider).confirmPanel, isNotNull);
    overlay.dismissInspector();
    expect(container.read(fieldOverlayProvider).showInspector, isFalse);
    confirm.dismissConfirmPanel();
    expect(
      container.read(fieldOverlayProvider).openMultiCardKey,
      'self_grave',
    );
  });

  for (final anchor in const [
    Rect.fromLTWH(-20, -20, 40, 40),
    Rect.fromLTWH(1260, -20, 40, 40),
    Rect.fromLTWH(-20, 780, 40, 40),
    Rect.fromLTWH(1260, 780, 40, 40),
  ]) {
    testWidgets('实际 DuelConfirmDialog 将 $anchor 浮卡夹进 safeRect', (tester) async {
      const size = Size(1280, 800);
      const spec = DuelRoomLayoutSpec.fixed;
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(() {
        tester.view
          ..resetPhysicalSize()
          ..resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            cardConfirmProvider.overrideWith(_FloatConfirmNotifier.new),
            duelBoardProvider.overrideWith(_TestDuelBoardNotifier.new),
            duelCardInfoProvider.overrideWith(_TestCardInfoNotifier.new),
          ],
          child: MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(
                size: size,
                viewPadding: EdgeInsets.zero,
                padding: EdgeInsets.zero,
              ),
              child: DuelRoomLayout(
                spec: spec,
                child: Scaffold(
                  body: Stack(
                    children: [DuelConfirmDialog(slotRectOf: (_) => anchor)],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 150));

      expect(find.byType(ConfirmFloatingCard), findsOneWidget);
      final rect = tester.getRect(
        find.byKey(const ValueKey('confirm-floating-card')),
      );
      expect(rect.left, greaterThanOrEqualTo(spec.safeRect.left));
      expect(rect.top, greaterThanOrEqualTo(spec.safeRect.top));
      expect(rect.right, lessThanOrEqualTo(spec.safeRect.right));
      expect(rect.bottom, lessThanOrEqualTo(spec.safeRect.bottom));
    });
  }
}

class _FloatConfirmNotifier extends CardConfirmNotifier {
  @override
  CardConfirmState build() =>
      const CardConfirmState(floatPreviewCodes: [1001], floatPreviewOwner: 0);
}

/// 只覆盖 board 子状态：浮动卡片归属读 board 的 myController。
class _TestDuelBoardNotifier extends DuelBoardNotifier {
  @override
  DuelBoardState build() => const DuelBoardState(myController: 0);
}

/// 卡名统一返回 null（渲染成 Card #code），避免测试依赖真实卡库服务。
class _TestCardInfoNotifier extends DuelCardInfoNotifier {
  @override
  DuelCardInfoState build() => const DuelCardInfoState();

  @override
  pkg.CardInfo? getCardInfo(int code) => null;
}
