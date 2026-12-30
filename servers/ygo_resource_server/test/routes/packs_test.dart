/// 卡包端点 handler 单测：/packs 列表、/packs/:id 详情、/packs/by-card/:code
/// 反查，覆盖成功 / 400 / 404 / 405 / 503 路径（数据用真实子模块，只读）。
library;

import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:mocktail/mocktail.dart';
import 'package:resource_pack_mycard/ygo_pack_mycard.dart';
import 'package:test/test.dart';

import '../../routes/packs/index.dart' as packs_index;
import '../../routes/packs/[id]/index.dart' as pack_detail;
import '../../routes/packs/by-card/[code].dart' as packs_by_card;

class _MockRequestContext extends Mock implements RequestContext {}

void main() {
  const dataDir =
      '../../packages/resource_pack_mycard/vendor/ygopro-card-list';
  late MycardPackRepository repo;

  setUpAll(() {
    repo = MycardPackRepository(dataDir);
  });

  RequestContext ctx(
    String method,
    String path, {
    MycardPackRepository? repository,
  }) {
    final context = _MockRequestContext();
    when(
      () => context.read<MycardPackRepository>(),
    ).thenReturn(repository ?? repo);
    when(() => context.request).thenReturn(
      Request(method, Uri.parse('http://localhost$path')),
    );
    return context;
  }

  group('GET /packs', () {
    test('默认第一页 20 条，摘要不含 cards', () async {
      final resp = await packs_index.onRequest(ctx('GET', '/packs'));
      expect(resp.statusCode, HttpStatus.ok);
      final body = await resp.json() as Map<String, dynamic>;
      expect(body['page'], 1);
      expect(body['size'], 20);
      expect(body['total'], 422);
      final packs = body['packs'] as List<dynamic>;
      expect(packs, hasLength(20));
      final first = packs.first as Map<String, dynamic>;
      expect(first['id'], isNotNull);
      expect(first['code'], isNotNull);
      expect(first['name'], isNotNull);
      expect(first['releaseDate'], isNotNull);
      expect(first['cardCount'], isA<int>());
      expect(first.containsKey('cards'), isFalse);
    });

    test('keyword 过滤命中 LEGACY', () async {
      final resp = await packs_index.onRequest(
        ctx('GET', '/packs?keyword=LEGACY'),
      );
      expect(resp.statusCode, HttpStatus.ok);
      final body = await resp.json() as Map<String, dynamic>;
      expect(body['total'], greaterThanOrEqualTo(1));
      final ids = [
        for (final p in body['packs'] as List<dynamic>)
          (p as Map<String, dynamic>)['id'],
      ];
      expect(ids, contains('2024-01-27 LEDE'));
    });

    test('size 上限 100，page 非法回退 1', () async {
      final resp = await packs_index.onRequest(
        ctx('GET', '/packs?page=-3&size=1000'),
      );
      final body = await resp.json() as Map<String, dynamic>;
      expect(body['page'], 1);
      expect(body['size'], 100);
      expect((body['packs'] as List<dynamic>), hasLength(100));
    });

    test('超出末页返回空列表但保留 total', () async {
      final resp = await packs_index.onRequest(
        ctx('GET', '/packs?page=999&size=20'),
      );
      final body = await resp.json() as Map<String, dynamic>;
      expect(body['total'], 422);
      expect(body['packs'], isEmpty);
    });

    test('非 GET → 405', () async {
      final resp = await packs_index.onRequest(ctx('POST', '/packs'));
      expect(resp.statusCode, HttpStatus.methodNotAllowed);
    });

    test('数据目录损坏 → 503', () async {
      final resp = await packs_index.onRequest(
        ctx(
          'GET',
          '/packs',
          repository: MycardPackRepository('/no/such/pack-dir'),
        ),
      );
      expect(resp.statusCode, HttpStatus.serviceUnavailable);
      final body = await resp.json() as Map<String, dynamic>;
      expect(body['success'], isFalse);
    });
  });

  group('GET /packs/:id', () {
    test('URL 编码的中文/空格 id → 200 + 卡片明细', () async {
      final resp = await pack_detail.onRequest(
        ctx('GET', '/packs/x'),
        '2024-01-27%20LEDE',
      );
      expect(resp.statusCode, HttpStatus.ok);
      final body = await resp.json() as Map<String, dynamic>;
      expect(body['id'], '2024-01-27 LEDE');
      expect(body['code'], 'LEDE');
      expect(body['cardCount'], 80);
      final cards = body['cards'] as List<dynamic>;
      expect(cards, hasLength(80));
      final first = cards.first as Map<String, dynamic>;
      expect(first['code'], 2333466);
      expect(first['setCode'], 'LEDE-JP001');
      expect(first['rarity'], isNotEmpty);
    });

    test('不存在 → 404', () async {
      final resp = await pack_detail.onRequest(
        ctx('GET', '/packs/x'),
        'no-such-pack',
      );
      expect(resp.statusCode, HttpStatus.notFound);
      final body = await resp.json() as Map<String, dynamic>;
      expect(body['success'], isFalse);
    });

    test('非 GET → 405', () async {
      final resp = await pack_detail.onRequest(
        ctx('DELETE', '/packs/x'),
        '2024-01-27 LEDE',
      );
      expect(resp.statusCode, HttpStatus.methodNotAllowed);
    });
  });

  group('GET /packs/by-card/:code', () {
    test('命中：返回卡位号/卡包名/稀有度与卡包 id', () async {
      final resp = await packs_by_card.onRequest(
        ctx('GET', '/packs/by-card/2333466'),
        '2333466',
      );
      expect(resp.statusCode, HttpStatus.ok);
      final body = await resp.json() as Map<String, dynamic>;
      expect(body['cardCode'], 2333466);
      expect(body['total'], greaterThanOrEqualTo(1));
      final first = (body['packs'] as List<dynamic>).first
          as Map<String, dynamic>;
      expect(first['setCode'], 'LEDE-JP001');
      expect(first['packId'], '2024-01-27 LEDE');
      expect(first['packName'], contains('LEGACY OF DESTRUCTION'));
      expect(first['rarity'], isNotEmpty);
      expect(first['releaseDate'], '2024-01-27');
    });

    test('未收录卡号 → 200 空列表', () async {
      final resp = await packs_by_card.onRequest(
        ctx('GET', '/packs/by-card/1'),
        '1',
      );
      expect(resp.statusCode, HttpStatus.ok);
      final body = await resp.json() as Map<String, dynamic>;
      expect(body['total'], 0);
      expect(body['packs'], isEmpty);
    });

    test('非数字卡号 → 400', () async {
      final resp = await packs_by_card.onRequest(
        ctx('GET', '/packs/by-card/abc'),
        'abc',
      );
      expect(resp.statusCode, HttpStatus.badRequest);
      final body = await resp.json() as Map<String, dynamic>;
      expect(body['success'], isFalse);
    });

    test('非 GET → 405', () async {
      final resp = await packs_by_card.onRequest(
        ctx('PUT', '/packs/by-card/2333466'),
        '2333466',
      );
      expect(resp.statusCode, HttpStatus.methodNotAllowed);
    });
  });
}
