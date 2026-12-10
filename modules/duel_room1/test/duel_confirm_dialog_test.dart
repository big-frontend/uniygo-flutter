import 'package:biz/duel/field/card_confirm_provider.dart';
import 'package:biz/duel/states/card_confirm_state.dart';
import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/duel/states/duel_board_state.dart';
import 'package:biz/duel/field/duel_card_info_provider.dart';
import 'package:biz/duel/states/duel_card_info_state.dart';
import 'package:biz/duel/field/inspector_provider.dart';
import 'package:biz/duel/field/action_menu_provider.dart';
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
        inspectorProvider.overrideWith(InspectorNotifier.new),
        cardConfirmProvider.overrideWith(CardConfirmNotifier.new),
      ],
    );
    addTearDown(container.dispose);
    final overlay = container.read(inspectorProvider.notifier);
    final confirm = container.read(cardConfirmProvider.notifier);

    overlay.openMultiCardInspector('self_grave');
    confirm.showConfirmPanel(title: '确认卡', codes: const [1001]);
    overlay.applyInspect(1001, null, preserveMultiCardInspector: true);

    expect(container.read(inspectorProvider).showInspector, isTrue);
    expect(
      container.read(inspectorProvider).multiCardKey,
      'self_grave',
    );
    expect(container.read(cardConfirmProvider).confirmPanel, isNotNull);
    overlay.dismissInspector();
    expect(container.read(inspectorProvider).showInspector, isFalse);
    confirm.dismissConfirmPanel();
    expect(
      container.read(inspectorProvider).multiCardKey,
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
                  body: Stack(children: [_ConfirmDialogHost(anchor: anchor)]),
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

/// 页面侧订阅的等价物：从 provider 取 cardConfirm / board 切片后注入弹层。
///
/// 弹层本身是纯组件（只吃 props），provider 读取由调用方负责——这里复现
/// duel_field_page 里那段 Consumer 的取值方式。
class _ConfirmDialogHost extends ConsumerWidget {
  const _ConfirmDialogHost({required this.anchor});

  final Rect anchor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final panel = ref.watch(cardConfirmProvider.select((s) => s.confirmPanel));
    final preview = ref.watch(
      cardConfirmProvider.select(
        (s) => (
          isFloat: s.isFloatPreview,
          owner: s.floatPreviewOwner,
          isExtra: s.floatPreviewIsExtra,
          codes: s.floatPreviewCodes,
          index: s.floatPreviewIndex,
        ),
      ),
    );
    // 卡名缓存到达时刷新面板/浮卡文字。
    ref.watch(duelCardInfoProvider.select((s) => s.version));
    final myController = ref.watch(
      duelBoardProvider.select((s) => s.myController),
    );
    final confirmN = ref.read(cardConfirmProvider.notifier);
    final cardInfoN = ref.read(duelCardInfoProvider.notifier);
    return DuelConfirmDialog(
      slotRectOf: (_) => anchor,
      panel: panel,
      floatPreviewCodes: preview.codes,
      floatPreviewOwner: preview.owner,
      floatPreviewIsExtra: preview.isExtra,
      floatPreviewIndex: preview.index,
      isFloatPreview: preview.isFloat,
      myController: myController,
      cardNameBuilder: (code) =>
          cardInfoN.getCardInfo(code)?.name ?? 'Card #$code',
      onDismiss: confirmN.dismissConfirmPanel,
    );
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
