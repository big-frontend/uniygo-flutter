import 'package:biz/widgets/card_detail_inspector.dart';
import 'package:deck_hub1/src/card_pack/card_pack_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resource_data/card_info.dart';
import 'package:resource_pack_ygoprodeck/ygo_pack_ygoprodeck.dart';

const _packs = [
  YgoprodeckPack(
    name: 'Soulburning Volcano',
    code: 'DUNE',
    cardCount: 2,
    releaseDate: '2023-08-10',
  ),
  YgoprodeckPack(
    name: 'Legacy of Destruction',
    code: 'LEDE',
    cardCount: 1,
    releaseDate: '2024-05-02',
  ),
];

const _cards = {
  'Soulburning Volcano': [
    CardInfo(code: 100, type: 1, name: '蛇眼炎龙', desc: '怪兽'),
    CardInfo(code: 200, type: 4, name: '落穴', desc: '陷阱'),
  ],
  'Legacy of Destruction': [
    CardInfo(code: 300, type: 1, name: '白龙', desc: '怪兽'),
  ],
};

Widget _page({List<String>? cardCalls}) => MaterialApp(
  home: CardPackPage(
    loadPacks: () async => _packs,
    loadCards: (name) async {
      cardCalls?.add(name);
      return _cards[name] ?? const [];
    },
  ),
);

Matrix4 _tileMatrix(WidgetTester tester, int code) {
  final transforms = tester.widgetList<Transform>(
    find.descendant(
      of: find.byKey(ValueKey('card-pack-card-$code')),
      matching: find.byType(Transform),
    ),
  );
  return transforms.first.transform;
}

void main() {
  testWidgets('卡包页展示卡包列表并支持按名称或编号搜索', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(844, 390));
    await tester.pumpWidget(_page());
    await tester.pumpAndSettle();

    expect(find.text('Soulburning Volcano'), findsOneWidget);
    expect(find.text('Legacy of Destruction'), findsOneWidget);
    expect(find.text('共 2 个卡包'), findsOneWidget);
    expect(find.text('DUNE · 2 张 · 2023-08-10'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('card-pack-search')), 'lede');
    await tester.pump();
    expect(find.text('Legacy of Destruction'), findsOneWidget);
    expect(find.text('Soulburning Volcano'), findsNothing);
    expect(find.text('共 1 个卡包'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('card-pack-search')), '不存在');
    await tester.pump();
    expect(find.byKey(const ValueKey('empty-card-packs')), findsOneWidget);
    expect(find.text('未找到匹配的卡包'), findsOneWidget);
    await tester.tap(find.text('查看全部'));
    await tester.pump();
    expect(find.text('Soulburning Volcano'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('点开卡包复用 3D 卡墙展示该包卡片，点卡片打开详情浮层', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(844, 390));
    final calls = <String>[];
    await tester.pumpWidget(_page(cardCalls: calls));
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey('card-pack-tap-Soulburning Volcano')),
    );
    await tester.pumpAndSettle();

    expect(calls, ['Soulburning Volcano']);
    expect(find.byKey(const ValueKey('card-pack-title')), findsOneWidget);
    expect(find.text('Soulburning Volcano'), findsOneWidget);
    expect(find.text('DUNE · 2 张'), findsOneWidget);
    expect(find.text('共 2 张'), findsOneWidget);
    expect(find.byKey(const ValueKey('card-pack-card-100')), findsOneWidget);
    expect(find.byKey(const ValueKey('card-pack-card-200')), findsOneWidget);

    // 卡墙沿用卡池的透视偏转：卡片带透视投影与 Y 轴旋转。
    final matrix = _tileMatrix(tester, 100);
    expect(matrix.entry(3, 2), isNot(0));
    expect(matrix.entry(2, 0), isNot(0));

    await tester.tap(find.byKey(const ValueKey('card-pack-tap-100')));
    await tester.pumpAndSettle();
    expect(find.byType(CardDetailInspector), findsOneWidget);
    expect(find.text('蛇眼炎龙'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('card-detail-close')));
    await tester.pumpAndSettle();
    expect(find.byType(CardDetailInspector), findsNothing);

    // 返回卡包列表。
    await tester.tap(find.byKey(const ValueKey('card-pack-back')));
    await tester.pumpAndSettle();
    expect(find.text('共 2 个卡包'), findsOneWidget);
    expect(find.text('Legacy of Destruction'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('卡包或卡片加载失败时可重试', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(844, 390));
    var packAttempts = 0;
    var cardAttempts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: CardPackPage(
          loadPacks: () async {
            packAttempts++;
            if (packAttempts == 1) throw Exception('network');
            return _packs;
          },
          loadCards: (name) async {
            cardAttempts++;
            if (cardAttempts == 1) throw Exception('network');
            return _cards[name] ?? const [];
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('card-pack-retry')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('card-pack-retry')));
    await tester.pumpAndSettle();
    expect(find.text('Soulburning Volcano'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('card-pack-tap-Soulburning Volcano')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('card-pack-cards-retry')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('card-pack-cards-retry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('card-pack-card-100')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
