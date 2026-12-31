import 'package:biz/widgets/banlist_detail_dialog.dart';
import 'package:biz/widgets/card_detail_inspector.dart';
import 'package:deck_hub1/src/card_pool/card_pool_page.dart';
import 'package:deck_hub1/src/widgets/card_search_filter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resource_data/card_info.dart';
import 'package:resource_data/env_config.dart';
import 'package:resource_data/lf_table.dart';

/// 怪兽卡（type=1）与陷阱卡（type=4），用于验证大类筛选的掩码。
const _monster = CardInfo(code: 100, type: 1, name: '青眼白龙', desc: '通常怪兽');
const _trap = CardInfo(code: 200, type: 4, name: '落穴', desc: '反击陷阱');
const _bannedMonster = CardInfo(code: 300, type: 1, name: '混沌帝龙', desc: '禁止卡');

class _SearchLog {
  final calls = <({String? query, int? cardType})>[];
}

Future<List<CardInfo>> _fakeSearch(
  _SearchLog log, {
  String? query,
  int? cardType,
  int maxResults = 100000,
}) async {
  log.calls.add((query: query, cardType: cardType));
  final all = [_monster, _trap, _bannedMonster];
  return all
      .where((c) => query == null || c.name.contains(query))
      .where((c) => cardType == null || (c.type & cardType) != 0)
      .take(maxResults)
      .toList();
}

LfTable _table(String name, Map<int, LfType> limits) => LfTable(
  name: name,
  lfInfos: {
    for (final entry in limits.entries)
      entry.key: LfInfo(code: entry.key, limit: entry.value, name: ''),
  },
);

/// 正式环境 lflist 同时含 OCG 与 TCG 两套表；各怀旧环境使用独立卡表。
Future<Map<int, LfTable>> _fakeBanlist(EnvConfig config) async {
  if (config.type == EnvType.env408) {
    final table = _table('2006.3.1', {
      100: LfType.limited,
      300: LfType.forbidden,
    });
    return {table.hash: table};
  }
  if (config.type == EnvType.env1103 || config.type == EnvType.env1209) {
    final is1103 = config.type == EnvType.env1103;
    final table = _table(is1103 ? '2011.3.1' : '2012.9.1', {
      100: is1103 ? LfType.limited : LfType.forbidden,
      300: is1103 ? LfType.forbidden : LfType.semiLimited,
    });
    return {table.hash: table};
  }
  final ocg = _table('2026.10', {100: LfType.limited, 300: LfType.forbidden});
  final tcg = _table('2026.10 TCG', {
    100: LfType.semiLimited,
    300: LfType.forbidden,
  });
  return {ocg.hash: ocg, tcg.hash: tcg};
}

Widget _pool(_SearchLog log) => MaterialApp(
  home: CardPoolPage(
    search: ({String? query, int? cardType, int maxResults = 100000}) =>
        _fakeSearch(log, query: query, cardType: cardType),
    banlistLoader: _fakeBanlist,
  ),
);

/// 取卡片格子上最外层的 3D 变换矩阵（卡片自身沿弧形墙的偏转）。
Matrix4 _tileMatrix(WidgetTester tester, int code) {
  final transforms = tester.widgetList<Transform>(
    find.descendant(
      of: find.byKey(ValueKey('card-pool-card-$code')),
      matching: find.byType(Transform),
    ),
  );
  return transforms.first.transform;
}

void main() {
  testWidgets('卡池页无页头面板，默认按怪兽大类检索，点卡片弹详情浮层', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(844, 390));
    final log = _SearchLog();
    await tester.pumpWidget(_pool(log));
    await tester.pumpAndSettle();

    // 沉浸式：去掉页头与标题，仅在需要时保留悬浮返回键。
    expect(find.text('卡池'), findsNothing);
    expect(find.byKey(const ValueKey('card-pool-back')), findsNothing);

    // 默认筛选为「怪兽」，首次检索带上怪兽掩码。
    expect(log.calls.first.cardType, CardSearchFilter.defaults.broadTypeMask);
    expect(find.byKey(const ValueKey('card-pool-card-100')), findsOneWidget);
    expect(find.byKey(const ValueKey('card-pool-card-200')), findsNothing);
    expect(find.byKey(const ValueKey('card-pool-card-300')), findsOneWidget);
    expect(find.text('共 2 张'), findsOneWidget);

    // 3D 展示：卡片带透视投影并按所在列做 Y 轴偏转。
    final matrix = _tileMatrix(tester, 100);
    expect(matrix.entry(3, 2), isNot(0));
    expect(matrix.entry(2, 0), isNot(0));

    await tester.tap(find.byKey(const ValueKey('card-pool-tap-100')));
    await tester.pumpAndSettle();
    expect(find.byType(CardDetailInspector), findsOneWidget);
    expect(find.text('青眼白龙'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('card-detail-close')));
    await tester.pumpAndSettle();
    expect(find.byType(CardDetailInspector), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('切换大类与搜索词都会重新检索', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(844, 390));
    final log = _SearchLog();
    await tester.pumpWidget(_pool(log));
    await tester.pumpAndSettle();

    // 追加「陷阱」大类：掩码变成 怪兽|陷阱，两种卡都能出现。
    await tester.tap(find.byKey(const Key('card-pool-category-trap')));
    await tester.pumpAndSettle();
    expect(log.calls.last.cardType, 0x1 | 0x4);
    expect(find.byKey(const ValueKey('card-pool-card-100')), findsOneWidget);
    expect(find.byKey(const ValueKey('card-pool-card-200')), findsOneWidget);
    expect(find.text('共 3 张'), findsOneWidget);

    // 关键字检索：带上文本查询。
    await tester.enterText(find.byKey(const Key('card-pool-search')), '落穴');
    await tester.pumpAndSettle();
    expect(log.calls.last.query, '落穴');
    expect(find.byKey(const ValueKey('card-pool-card-200')), findsOneWidget);
    expect(find.byKey(const ValueKey('card-pool-card-100')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('五种环境切换：怀旧环境按各自卡表过滤禁止卡并显示禁限详情', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(844, 390));
    final log = _SearchLog();
    await tester.pumpWidget(_pool(log));
    await tester.pumpAndSettle();

    Finder badgeOf(int code, String label) => find.descendant(
      of: find.byKey(ValueKey('card-pool-card-$code')),
      matching: find.text(label),
    );

    // OCG：最新 OCG 表生效，全卡保留，禁止/限制角标各自标注。
    expect(find.text('OCG · 2026.10'), findsOneWidget);
    expect(
      tester.getCenter(find.byKey(const Key('card-pool-count'))).dy,
      closeTo(
        tester.getCenter(find.byKey(const Key('card-pool-search'))).dy,
        1,
      ),
    );
    expect(badgeOf(100, '限'), findsOneWidget);
    expect(badgeOf(300, '禁'), findsOneWidget);
    expect(find.text('共 2 张'), findsOneWidget);

    // TCG：自动挑出同一文件里最新的 TCG 表（表名带 TCG 后缀）。
    await tester.tap(find.byKey(const Key('card-pool-env-tcg')));
    await tester.pumpAndSettle();
    expect(find.text('TCG · 2026.10 TCG'), findsOneWidget);
    expect(badgeOf(100, '准'), findsOneWidget);
    expect(find.text('共 2 张'), findsOneWidget);

    // 408：禁止项同时表示「卡池外」，列表只留 408 可用卡。
    await tester.tap(find.byKey(const Key('card-pool-env-env408')));
    await tester.pumpAndSettle();
    expect(find.text('408 · 2006.3.1'), findsOneWidget);
    expect(find.byKey(const ValueKey('card-pool-card-300')), findsNothing);
    expect(find.byKey(const ValueKey('card-pool-card-100')), findsOneWidget);
    expect(badgeOf(100, '限'), findsOneWidget);
    expect(find.text('共 1 张'), findsOneWidget);
    for (final (env, date, visible, hidden, badge) in const [
      ('1103', '2011.3.1', 100, 300, '限'),
      ('1209', '2012.9.1', 300, 100, '准'),
    ]) {
      await tester.tap(find.byKey(Key('card-pool-env-env$env')));
      await tester.pumpAndSettle();
      expect(find.text('$env · $date'), findsOneWidget);
      expect(badgeOf(visible, badge), findsOneWidget);
      expect(find.byKey(ValueKey('card-pool-card-$hidden')), findsNothing);
      expect(find.text('共 1 张'), findsOneWidget);
      await tester.tap(find.byKey(const Key('card-pool-banlist-name')));
      await tester.pumpAndSettle();
      final dialog = tester.widget<BanlistDetailDialog>(
        find.byType(BanlistDetailDialog),
      );
      expect(dialog.lfTable.name, date);
      expect(dialog.lfTable.lfInfos[hidden]?.limit, LfType.forbidden);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('宽屏同样是全屏卡墙，详情以浮层展示', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    final log = _SearchLog();
    await tester.pumpWidget(_pool(log));
    await tester.pumpAndSettle();

    // 卡图按可用高度放大铺满视口，且不再有右侧停靠面板。
    final tile = tester.getSize(
      find.byKey(const ValueKey('card-pool-card-100')),
    );
    expect(tile.width, greaterThan(120));
    expect(tile.height, greaterThan(180));
    expect(find.text('选择卡片查看详情'), findsNothing);
    expect(find.text('卡池'), findsNothing);

    // 宽屏：环境/大类与禁限表并入头部同一行（与搜索框同一水平线）。
    final searchY = tester
        .getCenter(find.byKey(const Key('card-pool-search')))
        .dy;
    expect(
      tester.getCenter(find.byKey(const Key('card-pool-count'))).dy,
      closeTo(searchY, 1),
    );
    expect(
      (tester.getCenter(find.byKey(const Key('card-pool-env-ocg'))).dy -
              searchY)
          .abs(),
      lessThan(12),
    );
    expect(
      (tester
                  .getCenter(
                    find.byKey(const Key('card-pool-category-monster')),
                  )
                  .dy -
              searchY)
          .abs(),
      lessThan(12),
    );
    expect(
      (tester
                  .getCenter(
                    find.byKey(const ValueKey('card-pool-banlist-name')),
                  )
                  .dy -
              searchY)
          .abs(),
      lessThan(12),
    );

    await tester.tap(find.byKey(const ValueKey('card-pool-tap-100')));
    await tester.pumpAndSettle();
    expect(find.byType(CardDetailInspector), findsOneWidget);
    expect(find.byType(Dialog), findsNothing);

    // 点浮层外区域关闭。
    await tester.tapAt(const Offset(8, 8));
    await tester.pumpAndSettle();
    expect(find.byType(CardDetailInspector), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
