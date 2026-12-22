import 'dart:ui' show Tristate;

import 'package:biz/widgets/card_detail_inspector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resource_data/card_info.dart';

Widget _host(Widget child, {Size size = const Size(360, 640)}) => MaterialApp(
  home: Scaffold(
    body: Center(
      child: SizedBox(width: size.width, height: size.height, child: child),
    ),
  ),
);

void main() {
  const blueEyes = CardInfo(
    code: 89631139,
    type: 0x11, // 怪兽 | 通常
    name: '青眼白龙',
    attribute: 0x10,
    race: 0x2000,
    level: 8,
    attack: 3000,
    defense: 2500,
    desc: '以高攻击力著称的传说之龙。',
  );

  testWidgets('怪兽展示类型/属性/种族/等级/攻守与效果文本，且不显示卡密行', (tester) async {
    await tester.pumpWidget(
      _host(
        const CardDetailInspector(
          code: 89631139,
          info: blueEyes,
          onClose: _noop,
        ),
      ),
    );
    expect(find.text('青眼白龙'), findsOneWidget);
    expect(find.text('卡片详情'), findsOneWidget);
    expect(find.text('怪兽 通常'), findsOneWidget);
    expect(find.text(blueEyes.attributeText), findsOneWidget);
    expect(find.text(blueEyes.raceText), findsOneWidget);
    expect(find.text('★ 8'), findsOneWidget);
    expect(find.text('ATK 3000 / DEF 2500'), findsOneWidget);
    expect(find.text('以高攻击力著称的传说之龙。'), findsOneWidget);
    expect(find.text('#89631139'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('连接怪兽隐藏 DEF 并展示 LINK 与连接标记', (tester) async {
    const link = CardInfo(
      code: 1,
      type: 0x1 | 0x4000000,
      name: '连接怪',
      level: 2,
      attack: 1500,
      defense: 0,
      linkMarker: 0x10 | 0x1, // 上 + 下
    );
    await tester.pumpWidget(
      _host(const CardDetailInspector(code: 1, info: link)),
    );
    expect(find.text('ATK 1500'), findsOneWidget);
    expect(find.textContaining('DEF'), findsNothing);
    expect(find.text('LINK 2'), findsOneWidget);
    expect(find.text('连接 下 上'), findsOneWidget);
  });

  testWidgets('XYZ 负等级显示为正的 RANK，灵摆展示刻度', (tester) async {
    const xyz = CardInfo(
      code: 2,
      type: 0x1 | 0x800000,
      name: '超量怪',
      level: -4,
      attack: 2000,
      defense: 1000,
    );
    const pendulum = CardInfo(
      code: 3,
      type: 0x1 | 0x20 | 0x1000000,
      name: '灵摆怪',
      level: 4,
      lscale: 1,
      rscale: 8,
    );
    await tester.pumpWidget(
      _host(
        const Column(
          children: [
            Expanded(child: CardDetailInspector(code: 2, info: xyz)),
            Expanded(child: CardDetailInspector(code: 3, info: pendulum)),
          ],
        ),
      ),
    );
    expect(find.text('RANK 4'), findsOneWidget);
    expect(find.text('RANK -4'), findsNothing);
    expect(find.text('LV 4'), findsOneWidget);
    expect(find.text('灵摆 1/8'), findsOneWidget);
  });

  testWidgets('魔法卡不显示 ATK/DEF；负攻守显示 ?；禁限状态显示徽标', (tester) async {
    const magic = CardInfo(code: 4, type: 0x2, name: '魔法卡', desc: '抽两张卡');
    const unknown = CardInfo(
      code: 5,
      type: 0x1 | 0x20,
      name: '?攻守',
      level: 4,
      attack: -1,
      defense: -1,
    );
    await tester.pumpWidget(
      _host(
        const Column(
          children: [
            Expanded(child: CardDetailInspector(code: 4, info: magic)),
            Expanded(
              child: CardDetailInspector(
                code: 5,
                info: unknown,
                banlistStatus: '限制',
              ),
            ),
          ],
        ),
      ),
    );
    expect(find.textContaining('ATK'), findsOneWidget);
    expect(find.text('ATK ? / DEF ?'), findsOneWidget);
    expect(find.text('限制 (最多1张)'), findsOneWidget);
  });

  testWidgets('关闭按钮为 44 命中区且具备可访问语义', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      _host(const CardDetailInspector(code: 89631139, onClose: _noop)),
    );
    expect(find.bySemanticsLabel('关闭'), findsOneWidget);
    final node = tester.getSemantics(find.bySemanticsLabel('关闭'));
    expect(node.flagsCollection.isButton, isTrue);
    expect(node.flagsCollection.isEnabled, Tristate.isTrue);
    expect(
      tester.getSize(find.byKey(const ValueKey('card-detail-close'))),
      const Size.square(44),
    );
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    semantics.dispose();
  });
}

void _noop() {}
