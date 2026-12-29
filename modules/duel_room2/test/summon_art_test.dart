import 'package:duel_room2/duel_room2.dart';
import 'package:duel_room2/src/cards.dart';
import 'package:duel_room2/src/kit.dart';
import 'package:duel_room2/src/scenario.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _MissingCutoutBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    if (key == 'packages/duel_room2/assets/dragon.webp') {
      throw FlutterError('No cutout');
    }
    return rootBundle.load(key);
  }
}

void main() {
  testWidgets('专属立绘读取失败时显示对应卡图', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DefaultAssetBundle(
          bundle: _MissingCutoutBundle(),
          child: const SummonArt(RideCard.dragon),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final tile = tester.widget<ArtTile>(find.byType(ArtTile));
    expect(tile.index, RideCard.dragon.art);
    expect(tester.takeException(), isNull);
  });

  testWidgets('没有专属立绘的猎豹可用原卡面完成特殊召唤', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: RidingDuelPage()));
    for (final label in ['菜单', '切换到同调挑战', '夜影猎豹', '特殊召唤']) {
      await tester.tap(find.text(label));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
    }
    expect(
      tester.widget<SummonArt>(find.byType(SummonArt)).card,
      RideCard.panther,
    );
    expect(
      tester
          .widget<ArtTile>(
            find.descendant(
              of: find.byType(SummonArt),
              matching: find.byType(ArtTile),
            ),
          )
          .index,
      RideCard.panther.art,
    );
    expect(find.text('★ 4     ATK  1600     DEF  1000'), findsOneWidget);
    await tester.tap(find.text('继续决斗'));
    await tester.pump();
    expect(find.byType(SummonArt), findsNothing);
    expect(find.text('进入战斗'), findsOneWidget);
  });
}
