import 'package:flame/components.dart' show Vector2;
import 'package:flame_riverpod/flame_riverpod.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:duel_room1/field/duel_field_game.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _gameHost(DuelFieldGame game, {Size? size}) {
  final widget = RiverpodAwareGameWidget<DuelFieldGame>(
    key: GlobalKey<RiverpodAwareGameWidgetState<DuelFieldGame>>(),
    game: game,
  );
  return ProviderScope(
    child: size == null
        ? widget
        : SizedBox(width: size.width, height: size.height, child: widget),
  );
}

void main() {
  testWidgets('窗口变化后 LP 始终对齐额外卡组外侧，长手牌可覆盖名牌', (tester) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    final game = DuelFieldGame(listenProviders: false);
    await tester.pumpWidget(_gameHost(game));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    game.setHandBarsVisible(true);
    for (final size in const [
      Size(1440, 900),
      Size(800, 800),
      Size(667, 320),
    ]) {
      tester.view.physicalSize = size;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      for (final self in [true, false]) {
        final slot = DuelFieldLayout.extraSlotPos(isSelf: self);
        final edge = game.worldToWidget(
          Vector2(
            slot.dx * game.activeLayout.columnStretch +
                (self ? -.5 : .5) * DuelFieldLayout.slotWidth,
            slot.dy + (self ? .5 : -.5) * DuelFieldLayout.slotHeight,
          ),
        );
        final status = self
            ? game.selfStatusComponent
            : game.oppStatusComponent;
        final rect = status.toRect();
        expect(self ? rect.right : rect.left, closeTo(edge.dx, .01));
        expect(
          self ? rect.top - edge.dy : edge.dy - rect.bottom,
          greaterThan(0),
        );
      }
    }
    final bar = game.handFanSelfComponent;
    final lp = game.selfStatusComponent.toRect();
    bar.applyState(
      codes: List.filled(30, 1001),
      faceUp: false,
      selectedIndex: null,
      highlightedIndices: const {},
      checkedIndices: const {},
      chainOrderByIndex: const {},
      shuffleTick: 0,
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(game.selfStatusComponent.toRect(), lp);
    expect(bar.priority, greaterThan(game.selfStatusComponent.priority));
    final coversLp = List.generate(
      bar.cardCount,
      (i) => bar.cardSlotRect(i).overlaps(lp),
    ).any((v) => v);
    expect(coversLp, isTrue);
  });

  testWidgets('手机横屏常规手牌同样居中布扇并可覆盖名牌', (tester) async {
    addTearDown(tester.view.reset);
    tester.view
      ..physicalSize = const Size(844, 390)
      ..devicePixelRatio = 1;
    final game = DuelFieldGame(listenProviders: false);
    await tester.pumpWidget(_gameHost(game));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    game.setHandBarsVisible(true);
    final bar = game.handFanSelfComponent;
    bar.applyState(
      codes: List.filled(15, 1001),
      faceUp: false,
      selectedIndex: null,
      highlightedIndices: const {},
      checkedIndices: const {},
      chainOrderByIndex: const {},
      shuffleTick: 0,
    );
    await tester.pump(const Duration(milliseconds: 50));

    final lp = game.selfStatusComponent.toRect();
    final coversLp = List.generate(
      bar.cardCount,
      (i) => bar.cardSlotRect(i).overlaps(lp),
    ).any((v) => v);
    expect(coversLp, isTrue, reason: '手牌应可覆盖左下 LP 名牌（与桌面一致）');
    // 扇形以屏幕中线对称居中（首末卡槽中心的中点落在屏幕中心附近）。
    final first = bar.cardSlotRect(0).center.dx;
    final last = bar.cardSlotRect(bar.cardCount - 1).center.dx;
    expect((first + last) / 2, closeTo(844 / 2, 2));
  });

  testWidgets('compact hand cards have unique 44px screen targets', (
    tester,
  ) async {
    final taps = <int>[];
    final game = DuelFieldGame(listenProviders: false);
    game.onHandCardTap = (index, _) => taps.add(index);
    await tester.pumpWidget(_gameHost(game, size: const Size(640, 360)));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    game.setHandBarsVisible(true);
    game.handFanSelfComponent.applyState(
      codes: const [1001, 1002, 1003],
      faceUp: false,
      selectedIndex: null,
      highlightedIndices: const {},
      checkedIndices: const {},
      chainOrderByIndex: const {},
      shuffleTick: 0,
    );
    await tester.pump(const Duration(milliseconds: 50));

    final first = game.handFanSelfComponent.cardSlotRect(0).center;
    final second = game.handFanSelfComponent.cardSlotRect(1).center;
    await tester.tapAt(first);
    await tester.pump(const Duration(milliseconds: 50));
    expect(taps, [0]);

    await tester.tapAt(first.translate(-22, 0));
    await tester.pump(const Duration(milliseconds: 50));
    expect(taps, [0, 0]);

    final before = taps.length;
    await tester.tapAt(
      Offset((first.dx + second.dx) / 2, (first.dy + second.dy) / 2),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(taps.length, before + 1);
    // 两张卡重叠命中时取渲染在上层（下标更大）的那张。
    expect(taps.last, 1);
  });

  testWidgets('右键命中手牌派发 secondary 回调', (tester) async {
    final secondary = <int>[];
    final game = DuelFieldGame(
      listenProviders: false,
      contextMenuEnabled: true,
    );
    game.onHandCardTap = (_, _) {};
    game.onHandCardSecondaryTap = (index, _) => secondary.add(index);
    await tester.pumpWidget(_gameHost(game, size: const Size(640, 360)));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    game.setHandBarsVisible(true);
    final bar = game.handFanSelfComponent;
    bar.applyState(
      codes: const [1001],
      faceUp: false,
      selectedIndex: null,
      highlightedIndices: const {},
      checkedIndices: const {},
      chainOrderByIndex: const {},
      shuffleTick: 0,
    );
    await tester.pump(const Duration(milliseconds: 50));

    final pointer = TestPointer(
      1,
      PointerDeviceKind.mouse,
      1,
      kSecondaryMouseButton,
    );
    final center = bar.cardSlotRect(0).center;
    await tester.sendEventToBinding(pointer.down(center));
    await tester.pump();
    await tester.sendEventToBinding(pointer.up());
    await tester.pump();
    expect(secondary, [0]);
  });

  testWidgets('长按手牌触发预览回调且不触发主点击（触屏断点）', (tester) async {
    final taps = <int>[];
    final previews = <int>[];
    final game = DuelFieldGame(listenProviders: false);
    game.onHandCardTap = (index, _) => taps.add(index);
    await tester.pumpWidget(_gameHost(game, size: const Size(640, 360)));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    game.setHandBarsVisible(true);
    game.onHandCardLongPress = (index, _) => previews.add(index);
    final bar = game.handFanSelfComponent;
    bar.applyState(
      codes: const [1001],
      faceUp: false,
      selectedIndex: null,
      highlightedIndices: const {},
      checkedIndices: const {},
      chainOrderByIndex: const {},
      shuffleTick: 0,
    );
    await tester.pump(const Duration(milliseconds: 50));

    final center = bar.cardSlotRect(0).center;
    final pointer = TestPointer(1, PointerDeviceKind.touch);
    await tester.sendEventToBinding(pointer.down(center));
    await tester.pump(const Duration(milliseconds: 200));
    expect(previews, isEmpty, reason: '未达长按阈值不应触发预览');
    await tester.pump(const Duration(milliseconds: 400));
    expect(previews, [0]);
    await tester.sendEventToBinding(pointer.up());
    await tester.pump();
    expect(taps, isEmpty, reason: '长按结束后抬起不应再触发主点击');

    // 快速点击仍旧走主点击。
    await tester.sendEventToBinding(pointer.down(center));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.sendEventToBinding(pointer.up());
    await tester.pump();
    expect(taps, [0]);
  });

  testWidgets('hover 让手牌上浮，移出后回落', (tester) async {
    final game = DuelFieldGame(listenProviders: false);
    game.onHandCardTap = (_, _) {};
    await tester.pumpWidget(_gameHost(game, size: const Size(640, 360)));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    game.setHandBarsVisible(true);
    final bar = game.handFanSelfComponent;
    bar.applyState(
      codes: const [1001],
      faceUp: false,
      selectedIndex: null,
      highlightedIndices: const {},
      checkedIndices: const {},
      chainOrderByIndex: const {},
      shuffleTick: 0,
    );
    await tester.pump(const Duration(milliseconds: 50));

    final card = bar.cardOf(0)!;
    final restY = card.position.y;
    final center = bar.cardSlotRect(0).center;
    final pointer = TestPointer(1, PointerDeviceKind.mouse);

    await tester.sendEventToBinding(pointer.hover(center));
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 300));
    expect(card.position.y, lessThan(restY - 1), reason: 'hover 应上浮');

    await tester.sendEventToBinding(pointer.hover(const Offset(5, 5)));
    await tester.pump(const Duration(milliseconds: 300));
    expect(card.position.y, closeTo(restY, 1), reason: '移出后应回落');
  });
}
