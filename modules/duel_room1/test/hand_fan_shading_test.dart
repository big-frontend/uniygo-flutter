import 'dart:ui' as ui;

import 'package:duel_room1/field/duel_field_game.dart';
import 'package:flame/components.dart';
import 'package:flame_riverpod/flame_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('手牌外阴影不应覆盖相邻卡面，选卡时仍保留非候选卡压暗', (tester) async {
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
    final bar = game.handFanSelfComponent;
    bar.layoutFor(
      viewportSize: Vector2(640, 360),
      safeRect: const Rect.fromLTWH(0, 0, 640, 360),
    );
    void apply(Set<int> highlighted) => bar.applyState(
      codes: const [0, 0, 0],
      faceUp: true,
      selectedIndex: null,
      highlightedIndices: highlighted,
      checkedIndices: const {},
      chainOrderByIndex: const {},
      shuffleTick: 0,
    );
    apply(const {});
    await tester.pump(const Duration(milliseconds: 50));
    for (var i = 0; i < 3; i++) {
      final card = bar.cardOf(i)!;
      // 纯白卡面可精确区分阴影污染和主动置灰，不依赖网络卡图。
      card.add(
        RectangleComponent(
          size: card.size.clone(),
          paint: Paint()..color = Colors.white,
          priority: 1,
        ),
      );
    }
    await tester.pump(const Duration(milliseconds: 50));

    Future<int> redAt(int index, Vector2 point) async {
      final sample = bar.cardOf(index)!.positionOf(point);
      return (await tester.runAsync(() async {
        final recorder = ui.PictureRecorder();
        bar.renderTree(Canvas(recorder));
        final image = await recorder.endRecording().toImage(640, 360);
        final rgba = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        final red = rgba!.getUint8(
          (sample.y.floor() * 640 + sample.x.floor()) * 4,
        );
        image.dispose();
        return red;
      }))!;
    }

    expect(
      await redAt(0, Vector2(58, 45)),
      greaterThanOrEqualTo(250),
      reason: '相邻手牌的黑色阴影不应压暗正常卡图',
    );
    apply(const {1});
    await tester.pump(const Duration(milliseconds: 300));
    expect(bar.cardOf(0)!.dimmed, isTrue);
    expect(bar.cardOf(1)!.dimmed, isFalse);
    expect(
      await redAt(0, Vector2(32, 45)),
      lessThan(160),
      reason: '非候选卡仍应显示暗色',
    );
    expect(
      await redAt(1, Vector2(32, 45)),
      greaterThanOrEqualTo(250),
      reason: '候选卡保留正常卡面亮度',
    );
  });
}
