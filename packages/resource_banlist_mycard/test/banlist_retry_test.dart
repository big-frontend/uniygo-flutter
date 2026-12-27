import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:resource_banlist_mycard/src/banlist_service.dart';
import 'package:resource_data/env_config.dart';

void main() {
  test('手动下载成功后，迟到的预加载失败和空响应不会清除缓存', () async {
    final service = BanlistService();
    final pending = Completer<http.Response>();
    final preload = http.runWithClient(
      () => preloadBanlist(EnvConfig.production.lflistUrl),
      () => MockClient((_) => pending.future),
    );
    Future<void> download(String body) async {
      await http.runWithClient(
        () => service.fetchBanlists(EnvConfig.production),
        () => MockClient((_) async => http.Response(body, 200)),
      );
    }

    await download('!test\n12345 1');
    pending.complete(http.Response('', 503));
    await preload;
    expect(service.isLoaded, isTrue);
    await expectLater(download(''), throwsFormatException);
    expect(service.getAllLfTable().values.single.name, 'test');
  });
}
