import 'package:biz/widgets/ai/ai_bots.dart';
import 'package:biz/widgets/ai/ai_deck_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resource_data/card_info.dart';

const _bots = [
  AiBotInfo(
    name: '测试角色',
    deck: 'Blue-Eyes',
    label: '青眼',
    main: [89631139, 89631139, 46986414],
    extra: [38517737],
  ),
  AiBotInfo(
    name: '另一角色',
    deck: 'Exosister',
    label: '驱魔姐妹',
    main: [16889317],
  ),
];

Future<CardInfo?> _fakeLoader(int code) async => switch (code) {
  89631139 => const CardInfo(
    code: 89631139,
    type: 0x1 | 0x20 | 0x10,
    level: 8,
    attribute: 0x10,
    race: 0x2000,
    attack: 3000,
    defense: 2500,
    name: '青眼白龙',
    desc: '以高攻击力著称的传说之龙。',
  ),
  46986414 => const CardInfo(
    code: 46986414,
    type: 0x1 | 0x20,
    level: 7,
    name: '黑魔导',
  ),
  _ => null,
};

class _Host extends StatelessWidget {
  const _Host({required this.onSelected});

  final ValueChanged<AiDeckSelection?> onSelected;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: FilledButton(
          key: const ValueKey('open-picker'),
          onPressed: () async {
            final result = await showAiDeckPicker(
              context,
              bots: _bots,
              cardLoader: _fakeLoader,
            );
            onSelected(result);
          },
          child: const Text('打开'),
        ),
      ),
    );
  }
}

void main() {
  test('AiBotInfo 聚合重复卡密并保持首次出现顺序', () {
    final grouped = AiBotInfo.groupCodes([2, 1, 2, 3, 1]);
    expect(grouped.map((e) => (e.code, e.count)).toList(), [
      (2, 2),
      (1, 2),
      (3, 1),
    ]);
  });

  test('包内 WindBot 目录可加载且带完整卡表', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final bots = await loadAiBots();
    expect(bots.length, 68);
    final blueEyes = bots.firstWhere((bot) => bot.deck == 'Blue-Eyes');
    expect(blueEyes.label, '青眼');
    expect(blueEyes.main, isNotEmpty);
    expect(blueEyes.extra, isNotEmpty);
  });

  testWidgets('搜索、查看卡组并选择指定 AI', (tester) async {
    AiDeckSelection? selected;
    await tester.pumpWidget(
      MaterialApp(home: _Host(onSelected: (value) => selected = value)),
    );

    await tester.tap(find.byKey(const ValueKey('open-picker')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ai-deck-picker')), findsOneWidget);
    expect(find.text('青眼'), findsOneWidget);
    expect(find.text('驱魔姐妹'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('ai-picker-search')),
      'exosister',
    );
    await tester.pumpAndSettle();
    expect(find.text('青眼'), findsNothing);
    expect(find.text('驱魔姐妹'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('ai-picker-search')),
      '青眼',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ai-bot-view-Blue-Eyes')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ai-deck-preview')), findsOneWidget);
    expect(find.text('青眼白龙'), findsOneWidget);
    expect(find.text('黑魔导'), findsOneWidget);
    expect(find.text('×2'), findsOneWidget);

    // 切到额外卡组：无资料时回退显示卡密。
    await tester.tap(find.byKey(const ValueKey('ai-preview-zone-1')));
    await tester.pumpAndSettle();
    expect(find.text('#38517737'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('ai-preview-call')));
    await tester.pumpAndSettle();
    expect(selected?.deck, 'Blue-Eyes');
    expect(selected?.bot?.name, '测试角色');
  });

  testWidgets('随机 AI 返回空卡组标识', (tester) async {
    AiDeckSelection? selected;
    await tester.pumpWidget(
      MaterialApp(home: _Host(onSelected: (value) => selected = value)),
    );
    await tester.tap(find.byKey(const ValueKey('open-picker')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ai-picker-random')));
    await tester.pumpAndSettle();
    expect(selected, isNotNull);
    expect(selected!.deck, isNull);
  });
}
