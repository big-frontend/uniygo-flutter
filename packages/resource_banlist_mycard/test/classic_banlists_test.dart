import 'package:flutter_test/flutter_test.dart';
import 'package:resource_banlist_mycard/ygo_banlist_mycard.dart';
import 'package:resource_data/env_config.dart';
import 'package:resource_data/ygo_data.dart';

void main() {
  test('怀旧表可按房间 hash 校验，且不占用社区服 LF 序号', () async {
    final service = createMyCardBanListService();
    for (final (type, name, counts) in [
      (EnvType.env1103, '2011.3.1', [50, 66, 18]),
      (EnvType.env1209, '2012.9.1', [56, 61, 28]),
    ]) {
      final config = EnvConfig.fromType(type);
      expect(config.type, type);
      final cached = service.getAllLfTable(type: type);
      expect(await service.fetchBanlists(config), same(cached));
      final table = cached.values.single;
      expect(table.name, name);
      expect(service.getAllLfTable(type: EnvType.env408), isEmpty);
      expect(service.getAllLfTable(type: EnvType.staging), isEmpty);
      expect(service.getAllLfTable().containsKey(table.hash), isFalse);
      expect(service.getLfTable(table.hash)?.name, table.name);
      expect([
        for (final limit in LfType.values.take(3))
          table.lfInfos.values.where((item) => item.limit == limit).length,
      ], counts);
      final card = CardInfo(
        code: table.lfInfos.keys.first,
        name: '测试卡',
        type: 1,
      );
      expect(
        service.validateDeck([card], [], [], table.hash)?.errors,
        contains('测试卡 是禁止卡'),
      );
    }
  });
}
