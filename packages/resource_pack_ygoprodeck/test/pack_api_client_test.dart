import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:resource_pack_ygoprodeck/ygo_pack_ygoprodeck.dart';
import 'package:test/test.dart';

/// 真实 API 响应样本（2026-12 取自 db.ygoprodeck.com/api/v7）。
const _blueEyes = '''
{"id":89631139,"name":"Blue-Eyes White Dragon","typeline":["Dragon","Normal"],"type":"Normal Monster","frameType":"normal","desc":"This legendary dragon is a powerful engine of destruction.","race":"Dragon","atk":3000,"def":2500,"level":8,"attribute":"LIGHT"}
''';

void main() {
  const setsJson = '''
[
  {"set_name":"2-Player Starter Deck: Yuya & Declan","set_code":"YS15","num_of_cards":42,"tcg_date":"2015-05-28","set_image":"https://images.ygoprodeck.com/images/sets/YS15.jpg"},
  {"set_name":"No Date Pack","set_code":"NDP","num_of_cards":10},
  {"set_name":"Newest Pack","set_code":"NEW","num_of_cards":60,"tcg_date":"2027-03-19"},
  {"set_code":"BROKEN","num_of_cards":1}
]
''';

  test('YgoprodeckPack.parse 解析字段并丢弃缺名称/编号的坏数据', () {
    final pack = YgoprodeckPack.parse({
      'set_name': '2-Player Starter Deck: Yuya & Declan',
      'set_code': 'YS15',
      'num_of_cards': 42,
      'tcg_date': '2015-05-28',
      'set_image': 'https://images.ygoprodeck.com/images/sets/YS15.jpg',
    });
    expect(pack, isNotNull);
    expect(pack!.name, '2-Player Starter Deck: Yuya & Declan');
    expect(pack.code, 'YS15');
    expect(pack.cardCount, 42);
    expect(pack.releaseDate, '2015-05-28');
    expect(pack.imageUrl, 'https://images.ygoprodeck.com/images/sets/YS15.jpg');

    expect(YgoprodeckPack.parse({'set_code': 'BROKEN'}), isNull);
    expect(YgoprodeckPack.parse({'set_name': 'No Code'}), isNull);
  });

  test('fetchPacks 请求 cardsets.php 并按发行日期倒序、无日期排末尾', () async {
    Uri? captured;
    final client = YgoprodeckPackApiClient(
      client: MockClient((request) async {
        captured = request.url;
        return http.Response(setsJson, 200);
      }),
    );
    final packs = await client.fetchPacks();
    expect(captured!.path, '/api/v7/cardsets.php');
    expect(packs.map((p) => p.code), ['NEW', 'YS15', 'NDP']);
    expect(packs.last.releaseDate, isNull);
    expect(packs.last.imageUrl, isNull);
  });

  test('fetchPackCards 用 cardset 参数精确查询并复用卡片解析', () async {
    Uri? captured;
    final client = YgoprodeckPackApiClient(
      client: MockClient((request) async {
        captured = request.url;
        return http.Response('{"data":[${_blueEyes.trim()}]}', 200);
      }),
    );
    final cards = await client.fetchPackCards(
      ' 2-Player Starter Deck: Yuya & Declan ',
    );
    expect(
      captured!.queryParameters['cardset'],
      '2-Player Starter Deck: Yuya & Declan',
    );
    expect(cards, hasLength(1));
    expect(cards.single.code, 89631139);
    expect(cards.single.name, 'Blue-Eyes White Dragon');
    expect(cards.single.attack, 3000);
    expect(cards.single.defense, 2500);

    captured = null;
    expect(await client.fetchPackCards('  '), isEmpty);
    expect(captured, isNull);
  });

  test('卡包内无结果（HTTP 400）返回空列表', () async {
    final client = YgoprodeckPackApiClient(
      client: MockClient(
        (_) async => http.Response('{"error":"No card matching"}', 400),
      ),
    );
    expect(await client.fetchPackCards('Unknown Pack'), isEmpty);
  });
}
