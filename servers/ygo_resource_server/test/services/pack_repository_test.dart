/// MycardPackRepository 单测：直接读仓库内 resource_pack_mycard 子模块的真实
/// 卡包数据（422 个卡表 + pack.db.sql），校验目录解析与查询行为。
library;

import 'dart:io';

import 'package:resource_pack_mycard/ygo_pack_mycard.dart';
import 'package:test/test.dart';

void main() {
  const dataDir =
      '../../packages/resource_pack_mycard/vendor/ygopro-card-list';
  late MycardPackRepository repo;

  setUpAll(() {
    repo = MycardPackRepository(dataDir);
  });

  test('加载全部卡包并按发行日期倒序', () async {
    final packs = await repo.listPacks();
    expect(packs, hasLength(422));
    expect(repo.isLoaded, isTrue);
    for (var i = 1; i < packs.length; i++) {
      expect(
        packs[i - 1].releaseDate.compareTo(packs[i].releaseDate) >= 0,
        isTrue,
        reason: '${packs[i - 1].id} 应排在 ${packs[i].id} 之前',
      );
    }
  });

  test('按 id 取卡包：名称、卡位号与稀有度来自 pack.db.sql', () async {
    final lede = await repo.findById('2024-01-27 LEDE');
    expect(lede, isNotNull);
    expect(lede!.code, 'LEDE');
    expect(lede.releaseDate, '2024-01-27');
    expect(lede.name, contains('LEGACY OF DESTRUCTION'));
    expect(lede.cardCount, 80);
    expect(lede.cards.first.code, 2333466);
    expect(lede.cards.first.setCode, 'LEDE-JP001');
    expect(lede.cards.first.rarity, isNotEmpty);
    expect(lede.cards.any((c) => c.setCode == 'LEDE-JP001'), isTrue);
    expect(
      lede.cards.every((c) => c.setCode != null && c.rarity != null),
      isTrue,
    );

    final summary = lede.toSummaryJson();
    expect(summary['id'], '2024-01-27 LEDE');
    expect(summary['cardCount'], 80);
    expect(summary.containsKey('cards'), isFalse);
  });

  test('同名编号不同日期可区分（JF13 两天各一个卡包）', () async {
    final day22 = await repo.findById('2012-12-22 JF13');
    final day23 = await repo.findById('2012-12-23 JF13');
    expect(day22, isNotNull);
    expect(day23, isNotNull);
    expect(day22!.name, isNot(day23!.name));
    expect(day22.cardCount, 5);
    expect(day23.cardCount, 5);
  });

  test('SQL 无记录的旧卡包回退为编号（misc 文件）', () async {
    final misc = await repo.findById('2005-misc');
    expect(misc, isNotNull);
    expect(misc!.name, 'misc');
    expect(misc.releaseDate, '2005');
    expect(misc.cardCount, greaterThan(0));
    // 无明细时 setCode/rarity 为空，但仍保留卡号。
    expect(misc.cards.first.code, greaterThan(0));
    expect(misc.cards.first.setCode, isNull);
  });

  test('SQL 中的双引号转义被还原', () async {
    final glas = await repo.findById('2007-07-21 GLAS');
    expect(glas, isNotNull);
    expect(glas!.name, contains("GLADIATOR'S ASSAULT"));
    expect(glas.name, isNot(contains("''")));
  });

  test('按卡号反查卡包', () async {
    final prints = await repo.packsOfCard(2333466);
    expect(prints, isNotEmpty);
    final lede = prints.first;
    expect(lede.cardCode, 2333466);
    expect(lede.setCode, 'LEDE-JP001');
    expect(lede.packName, contains('LEGACY OF DESTRUCTION'));
    expect(lede.packId, '2024-01-27 LEDE');
    expect(lede.releaseDate, '2024-01-27');
    // 按发行日期倒序。
    for (var i = 1; i < prints.length; i++) {
      expect(
        prints[i - 1].releaseDate.compareTo(prints[i].releaseDate) >= 0,
        isTrue,
      );
    }
  });

  test('未收录卡号反查为空', () async {
    expect(await repo.packsOfCard(1), isEmpty);
  });

  test('关键字搜索匹配卡包名/编号/id，并忽略大小写', () async {
    final byName = await repo.search(keyword: 'legacy');
    expect(byName.total, greaterThanOrEqualTo(1));
    expect(byName.items.map((p) => p.id), contains('2024-01-27 LEDE'));

    final byCode = await repo.search(keyword: 'LEDE');
    expect(byCode.items.map((p) => p.code), contains('LEDE'));

    final byDate = await repo.search(keyword: '2024-01-27');
    expect(byDate.items.map((p) => p.id), contains('2024-01-27 LEDE'));

    final none = await repo.search(keyword: 'no-such-pack-zzz');
    expect(none.total, 0);
    expect(none.items, isEmpty);
  });

  test('分页：page/size 生效，越界页返回空', () async {
    final all = await repo.listPacks();
    final p1 = await repo.search(page: 1, size: 10);
    final p2 = await repo.search(page: 2, size: 10);
    expect(p1.total, 422);
    expect(p1.items, hasLength(10));
    expect(p1.items.first.id, all.first.id);
    expect(p2.items, hasLength(10));
    expect(p2.items.first.id, all[10].id);

    final beyond = await repo.search(page: 999, size: 10);
    expect(beyond.total, 422);
    expect(beyond.items, isEmpty);

    // 非法 page/size 兜底。
    expect((await repo.search(page: 0, size: 0)).items, hasLength(1));
  });

  test('数据目录缺失抛 MycardPackDataException', () async {
    final broken = MycardPackRepository('/path/not/exist/pack-data');
    await expectLater(
      broken.ensureLoaded(),
      throwsA(isA<MycardPackDataException>()),
    );
  });

  test('数据目录缺少 pack.db.sql 同样报错', () async {
    final tmp = Directory.systemTemp.createTempSync('pack_repo_test');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final broken = MycardPackRepository(tmp.path);
    await expectLater(
      broken.ensureLoaded(),
      throwsA(isA<MycardPackDataException>()),
    );
  });
}
