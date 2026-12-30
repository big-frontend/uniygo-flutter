import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:resource_pack_mycard/ygo_pack_mycard.dart';
import 'package:ygo_resource_server/http_utils.dart';

/// GET /packs/:id —— 卡包详情（含卡片明细；id 为卡表文件名去掉 `.ydk`，
/// 如 `2024-01-27 LEDE`，需 URL 编码）。不存在返回 404。
Future<Response> onRequest(RequestContext context, String id) async {
  if (context.request.method != HttpMethod.get) {
    return jsonError(HttpStatus.methodNotAllowed, 'Method not allowed');
  }
  final repo = context.read<MycardPackRepository>();
  final packId = decodeRouteParam(id);
  try {
    await repo.ensureLoaded();
  } on MycardPackDataException catch (e) {
    return jsonError(HttpStatus.serviceUnavailable, e.message);
  }

  final pack = await repo.findById(packId);
  if (pack == null) {
    return jsonError(HttpStatus.notFound, '卡包不存在: $packId');
  }
  return Response.json(body: pack.toJson());
}
