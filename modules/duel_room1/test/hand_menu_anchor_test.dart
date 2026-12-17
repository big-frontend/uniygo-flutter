import 'package:duel_room1/field/duel_field_game.dart';
import 'package:flame_riverpod/flame_riverpod.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('手牌菜单按显式下标锚定：cardRect(i) 跟选中卡走，不沿用旧 selectedIndex', (
    tester,
  ) async {
    final game = DuelFieldGame(listenProviders: false);
    await tester.pumpWidget(
      ProviderScope(
        child: SizedBox(
          width: 640,
          height: 360,
          child: RiverpodAwareGameWidget<DuelFieldGame>(
            key: GlobalKey<RiverpodAwareGameWidgetState<DuelFieldGame>>(),
            game: game,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    game.setHandBarsVisible(true);
    const codes = [1001, 1002, 1003, 1029];
    game.handFanSelfComponent.applyState(
      codes: codes,
      faceUp: true,
      selectedIndex: 0,
      highlightedIndices: const {},
      checkedIndices: const {},
      chainOrderByIndex: const {},
      shuffleTick: 0,
    );
    await tester.pump(const Duration(milliseconds: 50));

    final rectFirst = game.handCardRect(0)!;
    final rectLast = game.handCardRect(3)!;
    expect(rectFirst.center.dx, lessThan(rectLast.center.dx));
    // 旧选中仍是第 1 张时，按新下标查询必须拿到新卡的位置。
    expect(game.selectedHandCardRect(), rectFirst);
    expect(rectLast, isNot(rectFirst));

    // 游戏侧选中态同步到第 4 张后，selectedCardRect 也跟过去。
    game.handFanSelfComponent.applyState(
      codes: codes,
      faceUp: true,
      selectedIndex: 3,
      highlightedIndices: const {},
      checkedIndices: const {},
      chainOrderByIndex: const {},
      shuffleTick: 0,
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(game.selectedHandCardRect(), rectLast);
    expect(game.handCardRect(99), isNull);
  });
}