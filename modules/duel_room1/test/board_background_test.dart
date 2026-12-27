import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:duel_room1/field/components/board/board_component.dart';
import 'package:duel_room1/field/duel_field_game.dart';
import 'package:flame_riverpod/flame_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('两侧龙纹星盘随时间变化，系统减少动态效果时停在当前帧', (tester) async {
    await tester.binding.setSurfaceSize(const Size(960, 540));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final dispatcher = tester.binding.platformDispatcher;
    addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
    final game = DuelFieldGame(listenProviders: false);
    await tester.pumpWidget(
      ProviderScope(
        child: RiverpodAwareGameWidget<DuelFieldGame>(
          key: GlobalKey<RiverpodAwareGameWidgetState<DuelFieldGame>>(),
          game: game,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    final board = game.world.children.whereType<BoardComponent>().single;

    // 只采样龙纹附近，排除棋盘中央呼吸光和卡牌的影响。
    Future<Uint8List> crest(bool right) async {
      final center = game.activeLayout.crestCenter(right: right);
      final visible = game.camera.visibleWorldRect;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)
        ..translate(110 - center.dx, 110 - center.dy)
        ..scale(game.size.x / visible.width, game.size.y / visible.height)
        ..translate(-visible.left, -visible.top);
      board.render(canvas);
      final picture = recorder.endRecording();
      return (await tester.runAsync(() async {
        final image = await picture.toImage(220, 220);
        final data = await image.toByteData();
        image.dispose();
        picture.dispose();
        return data!.buffer.asUint8List();
      }))!;
    }

    for (final right in [false, true]) {
      final before = await crest(right);
      board.update(1);
      final after = await crest(right);
      var changed = 0;
      for (var i = 0; i < before.length; i += 4) {
        if ((before[i + 1] - after[i + 1]).abs() > 5) changed++;
      }
      expect(changed, greaterThan(300));
    }

    dispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    final still = await crest(false);
    board.update(1);
    expect(await crest(false), orderedEquals(still));
  });
}
