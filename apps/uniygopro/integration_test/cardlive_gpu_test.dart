import 'dart:io';

import 'package:cardlive/cardlive.dart';
import 'package:cardlive/src/monster_catalog.dart';
import 'package:cardlive/src/stage/monster_scene_stage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('真机 GPU 能初始化舞台并加载怪兽', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: CardLivePage()));
    final stage = tester.widget<MonsterSceneStage>(
      find.byType(MonsterSceneStage),
    );
    final actor = stage.controller.add(monsterCatalog.first);
    final clock = Stopwatch()..start();
    while (actor.status == StageActorStatus.loading &&
        clock.elapsed.inSeconds < 45) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 250)),
      );
      await tester.pump();
      expect(find.text('3D 舞台暂时无法启动'), findsNothing);
    }
    expect(actor.status, StageActorStatus.ready, reason: actor.error);
    expect(tester.takeException(), isNull);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(seconds: 2)),
    );
    await tester.pump();
    if (Platform.isAndroid) await binding.convertFlutterSurfaceToImage();
    await tester.pump();
    final bytes = await binding.takeScreenshot('cardlive-android');
    final file = File('${Directory.systemTemp.path}/cardlive-android.png');
    await file.writeAsBytes(bytes);
    debugPrint('GPU_SMOKE_SCREENSHOT ${file.path}');
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
