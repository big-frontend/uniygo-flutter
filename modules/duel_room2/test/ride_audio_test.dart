import 'package:duel_room2/duel_room2.dart';
import 'package:duel_room2/src/ride_audio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('每个骑行音效都有非空的 WAV 文件', () async {
    for (final cue in RideCue.values) {
      final data = await rootBundle.load(cue.asset);
      expect(data.getUint32(0), 0x52494646, reason: cue.name);
      expect(data.getUint32(8), 0x57415645, reason: cue.name);
      expect(data.lengthInBytes, greaterThan(44));
    }
  });

  testWidgets('预览可独立静音，重新挑战保留设置，全局静音优先', (tester) async {
    Future<void> tap(String label) async {
      await tester.tap(find.text(label));
      await tester.pump();
    }

    await tester.pumpWidget(const MaterialApp(home: RidingDuelPage()));
    await tap('菜单');
    await tap('关闭音效');
    expect(find.text('开启音效'), findsOneWidget);
    await tap('重新挑战');
    await tap('菜单');
    expect(find.text('开启音效'), findsOneWidget);
    await tap('开启音效');
    expect(find.text('关闭音效'), findsOneWidget);
    await tester.pumpWidget(
      const MaterialApp(home: RidingDuelPage(soundEnabled: false)),
    );
    expect(find.text('全局音效已关'), findsOneWidget);
    await tap('全局音效已关');
    expect(find.text('开启音效'), findsNothing);
    expect(find.text('关闭音效'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
