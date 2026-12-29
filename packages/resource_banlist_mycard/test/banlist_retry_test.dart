import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:resource_banlist_mycard/ygo_banlist_mycard.dart';
import 'package:resource_data/env_config.dart';

void main() {
  test('拉取失败不污染缓存，成功后复用缓存', () async {
    final service = createMyCardBanListService();
    var requests = 0;
    final client = MockClient((_) async {
      requests++;
      if (requests == 1) return http.Response('', 503);
      if (requests == 2) return http.Response('', 200);
      return http.Response('!env408\n12345 1', 200);
    });
    await http.runWithClient(() async {
      await expectLater(
        service.fetchBanlists(EnvConfig.env408),
        throwsException,
      );
      await expectLater(
        service.fetchBanlists(EnvConfig.env408),
        throwsA(isA<FormatException>()),
      );
      final tables = await service.fetchBanlists(EnvConfig.env408);
      expect(tables.values.single.name, 'env408');
      final cached = await service.fetchBanlists(EnvConfig.env408);
      expect(identical(cached, tables), isTrue);
      expect(service.getLfTable(tables.keys.single)?.name, 'env408');
    }, () => client);
    expect(requests, 3);
  });

  test('并发拉取去重，已加载后直接复用缓存', () async {
    final service = createMyCardBanListService();
    var requests = 0;
    final client = MockClient((_) async {
      requests++;
      await Future<void>.delayed(const Duration(milliseconds: 10));
      return http.Response('!prod\n12345 1', 200);
    });
    await http.runWithClient(() async {
      final first = await Future.wait([
        service.fetchBanlists(EnvConfig.production),
        service.fetchBanlists(EnvConfig.production),
      ]);
      expect(identical(first[0], first[1]), isTrue);
      final again = await service.fetchBanlists(EnvConfig.production);
      expect(identical(again, first[0]), isTrue);
    }, () => client);
    expect(requests, 1);
    expect(service.getAllLfTable().values.single.name, 'prod');
  });
}
