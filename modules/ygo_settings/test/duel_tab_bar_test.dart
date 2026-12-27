import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ygo_settings/theme/duel_tab_bar.dart';
import 'package:ygo_settings/theme/duel_theme.dart';

const _items = [
  DuelTabItem(value: 'watch', label: '比赛观看', key: ValueKey('watch')),
  DuelTabItem(value: 'decks', label: '卡组', key: ValueKey('decks')),
  DuelTabItem(value: 'pool', label: '卡池', key: ValueKey('pool')),
];

Widget _host({required String selected, required ValueChanged<String> onTap}) =>
    MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomRight,
          child: SizedBox(
            width: 380,
            child: DuelTabBar<String>(
              items: _items,
              selected: selected,
              onSelected: onTap,
            ),
          ),
        ),
      ),
    );

void main() {
  testWidgets('基于 TabBar：保留 Duel 配色、2px 指示器、无分隔线无水波纹', (tester) async {
    await tester.pumpWidget(_host(selected: 'watch', onTap: (_) {}));
    await tester.pumpAndSettle();

    final bar = tester.widget<TabBar>(find.byType(TabBar));
    expect(bar.isScrollable, isTrue);
    expect(bar.labelColor, DuelColors.accent);
    expect(bar.unselectedLabelColor, DuelColors.textMuted);
    expect(bar.dividerHeight, 0);
    expect(bar.dividerColor, Colors.transparent);
    expect(bar.splashFactory, NoSplash.splashFactory);
    expect(bar.indicatorSize, TabBarIndicatorSize.label);
    final indicator = bar.indicator! as UnderlineTabIndicator;
    expect(indicator.borderSide.color, DuelColors.accent);
    expect(indicator.borderSide.width, 2);
    expect(bar.controller!.index, 0);

    Color? colorOf(String label) =>
        DefaultTextStyle.of(tester.element(find.text(label))).style.color;
    expect(colorOf('比赛观看'), DuelColors.accent);
    expect(colorOf('卡组'), DuelColors.textMuted);
  });

  testWidgets('点击切换选中项并回调值；外部 selected 变化同步 TabController', (tester) async {
    final taps = <String>[];
    await tester.pumpWidget(_host(selected: 'watch', onTap: taps.add));
    await tester.pumpAndSettle();

    await tester.tap(find.text('卡组'));
    await tester.pumpAndSettle();
    expect(taps, ['decks']);

    await tester.pumpWidget(_host(selected: 'pool', onTap: taps.add));
    await tester.pumpAndSettle();
    final bar = tester.widget<TabBar>(find.byType(TabBar));
    expect(bar.controller!.index, 2);
    final color = DefaultTextStyle.of(
      tester.element(find.text('卡池')),
    ).style.color;
    expect(color, DuelColors.accent);
    expect(tester.takeException(), isNull);
  });
}
