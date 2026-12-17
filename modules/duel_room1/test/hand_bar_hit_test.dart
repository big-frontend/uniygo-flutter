import 'package:duel_room1/field/components/hand_fan/hand.dart';
import 'package:flame_riverpod/flame_riverpod.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:duel_room1/field/duel_field_game.dart';
import 'package:flame/game.dart';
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
    game.handFanSelfComponent!.applySnapshot(
      const HandSnapshot(
        codes: [1001, 1002, 1003],
        faceUp: false,
        selectedIndex: null,
        highlightedIndices: {},
        checkedIndices: {},
        chainOrderByIndex: {},
        shuffleTick: 0,
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));

    final first = game.handFanSelfComponent!.cardSlotRect(0).center;
    final second = game.handFanSelfComponent!.cardSlotRect(1).center;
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
    final bar = game.handFanSelfComponent!;
    bar.applySnapshot(
      const HandSnapshot(
        codes: [1001],
        faceUp: false,
        selectedIndex: null,
        highlightedIndices: {},
        checkedIndices: {},
        chainOrderByIndex: {},
        shuffleTick: 0,
      ),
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

  testWidgets('hover 让手牌上浮，移出后回落', (tester) async {
    final game = DuelFieldGame(listenProviders: false);
    game.onHandCardTap = (_, _) {};
    await tester.pumpWidget(_gameHost(game, size: const Size(640, 360)));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    game.setHandBarsVisible(true);
    final bar = game.handFanSelfComponent!;
    bar.applySnapshot(
      const HandSnapshot(
        codes: [1001],
        faceUp: false,
        selectedIndex: null,
        highlightedIndices: {},
        checkedIndices: {},
        chainOrderByIndex: {},
        shuffleTick: 0,
      ),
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
