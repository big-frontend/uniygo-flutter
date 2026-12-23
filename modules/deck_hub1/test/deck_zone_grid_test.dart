import 'package:deck_hub1/src/widgets/banlist_badge.dart';
import 'package:deck_hub1/src/widgets/deck_zone_grid.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resource_data/deck_info.dart';

void main() {
  testWidgets('禁限标记展示短标签，无限制时隐藏', (tester) async {
    for (final (status, label) in [('禁止', '禁'), ('限制', '限'), ('准限制', '准')]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: BanlistCornerBadge(status: status)),
        ),
      );
      expect(find.byTooltip(status), findsOneWidget);
      expect(find.text(label), findsOneWidget);
    }
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: BanlistCornerBadge(status: '无限制')),
      ),
    );
    expect(find.byType(Tooltip), findsNothing);
  });

  testWidgets('卡组分区展示真实数量，移除按钮不会触发详情', (tester) async {
    int? removed;
    int? selected;
    Widget grid(List<DeckCard> cards) => MaterialApp(
      home: Scaffold(
        body: DeckZoneGrid(
          title: '主卡组',
          cards: cards,
          banlistStatusOf: (_) => '准限制',
          onRemove: (code) => removed = code,
          onCardTap: (code) => selected = code,
        ),
      ),
    );
    await tester.pumpWidget(grid([]));
    expect(find.text('（空）'), findsOneWidget);
    await tester.pumpWidget(grid(const [DeckCard(code: 1, count: 2)]));
    expect(find.text('主卡组（2）'), findsOneWidget);
    expect(find.text('准'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close));
    expect(removed, 1);
    expect(selected, isNull);
    await tester.tap(find.text('x2'));
    expect(selected, 1);
  });
}
