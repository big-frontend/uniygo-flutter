import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:resource_data/deck_info.dart';
import 'package:resource_data/ygo_card_deck_exception.dart';
import 'package:resource_deck_mdpro3/services/deck_api_client.dart';
import 'package:test/test.dart';

/// 真实抓取的 YGOMobile 信封格式（rarnu.xyz:38383）
const _listEnvelope = {
  'code': 0,
  'message': '',
  'data': {
    'current': 1,
    'size': 2,
    'total': 9133,
    'pages': 4567,
    'records': [
      {
        'deckId': 'f3787c0258',
        'deckContributor': '周顺拐',
        'deckName': '不可见白森俱舍',
        'deckLike': 4,
        'deckCoverCard1': 60145298,
        'deckCoverCard2': 0,
        'deckCoverCard3': 0,
        'deckCase': 0,
        'deckProtector': 0,
        'lastDate': 1788046554000,
        'userId': 1151700,
      },
      {
        'deckId': 'fbcce4fd33',
        'deckContributor': '持恒',
        'deckName': '纯巧40go',
        'deckLike': 0,
        'deckCoverCard1': 0,
        'deckCoverCard2': 0,
        'deckCoverCard3': 0,
        'deckCase': 1080001,
        'deckProtector': 1070001,
        'lastDate': 1788010044321,
        'userId': 1069818,
      },
    ],
  },
};

const _detailEnvelope = {
  'code': 0,
  'message': '',
  'data': {
    'deckId': 'f3787c0258',
    'deckContributor': '周顺拐',
    'deckName': '不可见白森俱舍',
    'deckType': '',
    'deckRank': 0,
    'deckLike': 4,
    'deckUploadDate': 1787994726584,
    'deckUpdateDate': 1788046554000,
    'deckCoverCard1': 60145298,
    'deckCase': 0,
    'deckProtector': 0,
    'deckYdk':
        '#created by ygomobile\n'
        '#main\n'
        '60145298\n60145298\n21637502\n'
        '#extra\n'
        '80845034\n'
        '#side\n'
        '69540484\n69540484\n',
  },
};

/// 自建服务（servers/ygo_resource_server）平铺格式
const _flatList = {
  'decks': [
    {
      'deckId': 'demo',
      'name': '青眼白龙demo',
      'contributor': 'tester',
      'likeCount': 3,
      'isPublic': true,
      'rank': 0,
      'coverCode': 89631139,
      'updatedAt': '2024-01-01T00:00:00.000',
      'description': '',
    },
  ],
  'page': 1,
  'size': 20,
  'total': 1,
};

DeckApiClient _clientWith(Object body, {int status = 200}) => DeckApiClient(
  baseUrl: 'https://example.test',
  client: MockClient(
    (request) async => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    ),
  ),
);

void main() {
  test('默认使用 rarnu.xyz:38443 的 MDPro3 HTTPS 接口', () async {
    final api = DeckApiClient(
      client: MockClient((request) async {
        expect(request.url.scheme, 'https');
        expect(request.url.host, 'rarnu.xyz');
        expect(request.url.port, 38443);
        expect(request.url.path, '/api/mdpro3/deck/list');
        expect(request.headers['ReqSource'], 'MDPro3');
        return http.Response(
          jsonEncode(_listEnvelope),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    addTearDown(api.dispose);
    final page = await api.fetchDeckList();
    expect(page.decks, hasLength(2));
  });

  group('YGOMobile 信封格式', () {
    test('fetchDeckList 解析 records 分页', () async {
      final page = await _clientWith(_listEnvelope).fetchDeckList();
      expect(page.page, 1);
      expect(page.size, 2);
      expect(page.total, 9133);
      expect(page.decks, hasLength(2));

      final first = page.decks[0];
      expect(first.deckId, 'f3787c0258');
      expect(first.name, '不可见白森俱舍');
      expect(first.contributor, '周顺拐');
      expect(first.likeCount, 4);
      expect(first.coverCode, 60145298);
      expect(first.coverCodes, [60145298]);
      expect(first.updatedAt, isNotNull);

      // deckCoverCard1 为 0 且只有卡套 deckCase 时：卡套非卡牌编号，
      // 不作为封面卡图使用，coverCode 为 null（展示层渲染占位图）。
      expect(page.decks[1].coverCode, isNull);
      expect(page.decks[1].coverCodes, isEmpty);
    });

    test('封面编号按数字顺序保留，忽略空封面与卡套', () async {
      final page = await _clientWith({
        'decks': [
          {
            'deckId': 'stack',
            'deckCoverCard4': 44,
            'deckCoverCard2': 22,
            'deckCoverCard1': 11,
            'deckCoverCard3': 33,
            'deckCoverCard5': 0,
            'deckCoverCard10': 100,
            'deckCase': 999,
          },
        ],
      }).fetchDeckList();
      expect(page.decks.single.coverCode, 11);
      expect(page.decks.single.coverCodes, [11, 22, 33, 44, 100]);
      final roundTrip = page.decks.single.toJson();
      expect(roundTrip['coverCodes'], [11, 22, 33, 44, 100]);
    });

    test('fetchDeckDetail 解析 deckYdk 卡表', () async {
      final deck = await _clientWith(
        _detailEnvelope,
      ).fetchDeckDetail('f3787c0258');
      expect(deck.deckId, 'f3787c0258');
      expect(deck.name, '不可见白森俱舍');
      expect(deck.contributor, '周顺拐');
      expect(deck.likeCount, 4);
      expect(deck.coverCode, 60145298);
      expect(deck.mainCount, 3);
      expect(deck.extraCount, 1);
      expect(deck.sideCount, 2);
      // 重复卡合并数量
      final white = deck.mainDeck.firstWhere((c) => c.code == 60145298);
      expect(white.count, 2);
      final side = deck.sideDeck.single;
      expect(side.code, 69540484);
      expect(side.count, 2);
    });

    test('fetchDeckDetail 还原二次转义的 deckYdk 换行（字面量反斜杠+r/n）', () async {
      // 服务端把 YDK 换行二次转义：jsonDecode 后仍是字面量 \r\n，
      // 而非真实换行。直接按换行切会把整段当成一行、以 # 开头被跳过。
      final deck = await _clientWith({
        'code': 0,
        'data': {
          'deckId': 'escaped',
          'deckYdk':
              r'#main\r\n12345678\r\n12345678\r\n#extra\r\n87654321\r\n!side\r\n11111111\r\n',
        },
      }).fetchDeckDetail('escaped');
      expect(deck.mainCount, 2);
      expect(deck.extraCount, 1);
      expect(deck.sideCount, 1);
      expect(deck.mainDeck.single.code, 12345678);
      expect(deck.mainDeck.single.count, 2);
    });

    test('generateDeckId 解包字符串 data', () async {
      final id = await _clientWith({
        'code': 0,
        'message': '',
        'data': 'e022e583d5',
      }).generateDeckId();
      expect(id, 'e022e583d5');
    });

    test('fetchUserDecks 解析信封列表', () async {
      final decks = await _clientWith({
        'code': 0,
        'message': '',
        'data': [(_listEnvelope['data']! as Map)['records']![0]],
      }).fetchUserDecks(userId: 1151700, token: 'x');
      expect(decks, hasLength(1));
      expect(decks[0].deckId, 'f3787c0258');
      expect(decks[0].name, '不可见白森俱舍');
      expect(decks[0].contributor, '周顺拐');
    });

    test('fetchUserDecks 保留 deckYdk 卡表并兼容摘要记录', () async {
      final decks = await _clientWith({
        'code': 0,
        'message': '',
        'data': {
          'decks': [
            {
              'deckId': 'd1',
              'deckName': '云卡组',
              'deckContributor': '测试',
              'userId': 7,
              'isPublic': false,
              'deckYdk': '#main\n123\n123\n#extra\n456\n!side\n789\n',
            },
            {
              'deckId': 'd2',
              'deckName': '摘要卡组',
              'deckContributor': '测试',
              'userId': 7,
            },
          ],
        },
      }).fetchUserDecks(userId: 7, token: 'x');
      expect(decks, hasLength(2));
      expect(decks[0].mainCount, 2);
      expect(decks[0].mainDeck.single.code, 123);
      expect(decks[0].extraDeck.single.code, 456);
      expect(decks[0].sideDeck.single.code, 789);
      expect(decks[0].isPublic, isFalse);
      expect(decks[1].mainDeck, isEmpty);
      final cloud = decks[0].toDeckInfo(cloudDeckId: decks[0].deckId);
      expect(cloud.isCloud, isTrue);
      expect(cloud.mainCount, 2);
      // 复制到本地时不应带云卡组标记。
      expect(decks[0].toDeckInfo(deckName: '本地副本').isCloud, isFalse);
    });

    test('likeDeck 业务码非 0 时抛出服务端消息', () async {
      final api = _clientWith({
        'code': 10,
        'message': '点赞过于频繁，请于 10 分钟后再试',
        'data': null,
      });
      expect(
        () => api.likeDeck('f3787c0258'),
        throwsA(
          isA<YgoCardDeckException>()
              .having((e) => e.type, 'type', YgoCardDeckErrorType.serverError)
              .having((e) => e.message, 'message', contains('点赞过于频繁')),
        ),
      );
    });
  });

  group('平铺格式（自建服务兼容）', () {
    test('fetchDeckList 解析 {decks, page, size, total}', () async {
      final page = await _clientWith(_flatList).fetchDeckList();
      expect(page.total, 1);
      expect(page.decks.single.name, '青眼白龙demo');
      expect(page.decks.single.coverCode, 89631139);
      expect(page.decks.single.coverCodes, [89631139]);
    });
  });

  group('上传卡组 payload', () {
    test('同时携带自建服务字段与 YGOMobile 同步字段及兜底封面', () async {
      Map<String, dynamic>? sent;
      final api = DeckApiClient(
        baseUrl: 'https://example.test',
        client: MockClient((request) async {
          sent = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({'code': 0, 'message': '', 'data': true}),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      addTearDown(api.dispose);
      const deck = MdPro3DeckInfo(
        deckId: 'deck-1',
        name: '青眼白龙',
        description: '',
        mainDeck: [
          DeckCard(code: 89631139, count: 2),
          DeckCard(code: 70095154),
        ],
        extraDeck: [DeckCard(code: 23995346)],
        sideDeck: [DeckCard(code: 59793705, count: 2)],
      );

      await api.uploadDeck(
        deck: deck,
        userId: 42,
        contributor: 'kaiba',
        token: 'tok',
      );

      expect(sent, isNotNull);
      expect(sent!['contributor'], 'kaiba');
      expect(sent!['deckContributor'], 'kaiba');
      final payload = sent!['deck'] as Map<String, dynamic>;
      expect(payload['name'], '青眼白龙');
      expect(payload['deckName'], '青眼白龙');
      expect(payload['deckCoverCard1'], 89631139);
      expect(payload['coverCode'], 89631139);
      expect(payload['deckCoverCard2'], 0);
      expect(payload['deckCoverCard3'], 0);
      expect(payload['deckYdk'], contains('#main\n89631139\n89631139\n'));
      expect(payload['deckYdk'], contains('#extra\n23995346\n'));
      expect(payload['deckYdk'], contains('!side\n59793705\n59793705\n'));
      expect(payload['main'], isA<List>());
      expect(payload['extra'], isA<List>());
      expect(payload['side'], isA<List>());
    });

    test('显式 coverCode 优先于首卡', () async {
      Map<String, dynamic>? sent;
      final api = DeckApiClient(
        baseUrl: 'https://example.test',
        client: MockClient((request) async {
          sent = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({'code': 0, 'message': '', 'data': true}),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      addTearDown(api.dispose);
      const deck = MdPro3DeckInfo(
        deckId: 'deck-2',
        name: '英雄',
        coverCode: 59793705,
        mainDeck: [DeckCard(code: 89631139)],
      );
      await api.uploadDeck(deck: deck, userId: 1, contributor: 'u', token: 't');
      final payload = sent!['deck'] as Map<String, dynamic>;
      expect(payload['deckCoverCard1'], 59793705);
      expect(payload['coverCode'], 59793705);
    });
  });

  group('错误处理', () {
    test('请求超时映射为 timeout，便于界面提供明确提示', () async {
      final api = DeckApiClient(
        baseUrl: 'https://example.test',
        client: MockClient((_) async => throw TimeoutException('test timeout')),
      );
      addTearDown(api.dispose);
      await expectLater(
        api.fetchDeckList(),
        throwsA(
          isA<YgoCardDeckException>().having(
            (e) => e.type,
            'type',
            YgoCardDeckErrorType.timeout,
          ),
        ),
      );
    });
    test('HTTP 5xx 抛 serverError', () {
      final api = _clientWith({}, status: 500);
      expect(
        () => api.fetchDeckList(),
        throwsA(
          isA<YgoCardDeckException>().having(
            (e) => e.type,
            'type',
            YgoCardDeckErrorType.serverError,
          ),
        ),
      );
    });

    test('非 JSON 响应抛 parseError', () {
      final api = DeckApiClient(
        baseUrl: 'https://example.test',
        client: MockClient((request) async => http.Response('ok', 200)),
      );
      expect(() => api.fetchDeckList(), throwsA(isA<YgoCardDeckException>()));
    });
  });
}
