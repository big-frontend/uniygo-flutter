import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:resource_pack_mycard/ygo_pack_mycard.dart';
import 'package:ygo_resource_server/http_utils.dart';

/// GET /packs —— 卡包列表（query: keyword / page / size）。
///
/// 默认按发行日期倒序；keyword 匹配卡包名、编号、id 与发行日期。
Future<Response> onRequest(RequestContext context) async {
  if (context.request.method != HttpMethod.get) {
    return jsonError(HttpStatus.methodNotAllowed, 'Method not allowed');
  }
  final repo = context.read<MycardPackRepository>();
  final params = context.request.uri.queryParameters;
  final page = int.tryParse(params['page'] ?? '') ?? 1;
  final size = int.tryParse(params['size'] ?? '') ?? 20;

  try {
    await repo.ensureLoaded();
  } on MycardPackDataException catch (e) {
    return jsonError(HttpStatus.serviceUnavailable, e.message);
  }

  final result = await repo.search(
    keyword: params['keyword'] ?? '',
    page: page < 1 ? 1 : page,
    size: size.clamp(1, 100),
  );
  return Response.json(
    body: {
      'packs': [for (final pack in result.items) pack.toSummaryJson()],
      'page': page < 1 ? 1 : page,
      'size': size.clamp(1, 100),
      'total': result.total,
    },
  );
}
