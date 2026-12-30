import 'package:dart_frog/dart_frog.dart';

/// 服务自述：列出当前对外提供的资源端点。
/// 后续 pack / card 资源上线后，在对应分组里追加。
Response onRequest(RequestContext context) {
  return Response.json(
    body: {
      'service': 'ygo_resource_server',
      'endpoints': {
        'decks': [
          'GET /decks',
          'POST /decks',
          'GET /decks/:key',
          'PUT /decks/:key',
          'DELETE /decks/:key',
          'GET /decks/:key/ydk',
          'POST /decks/:key/ydk',
        ],
        'packs': [
          'GET /packs',
          'GET /packs/:id',
          'GET /packs/by-card/:code',
        ],
        'mdpro3': [
          'GET /api/mdpro3/deck/list',
          'GET /api/mdpro3/deck/:id',
          'POST /api/mdpro3/deck/like/:id',
          'POST /api/mdpro3/sync/single',
          'DELETE /api/mdpro3/sync/single',
        ],
      },
    },
  );
}
