import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:resource_pack_mycard/ygo_pack_mycard.dart';
import 'package:ygo_resource_server/http_utils.dart';

/// GET /packs/by-card/:code —— 收录了该卡号（passcode）的卡包记录，
/// 按发行日期倒序（含卡位号、卡包名、稀有度）。
Future<Response> onRequest(RequestContext context, String code) async {
  if (context.request.method != HttpMethod.get) {
    return jsonError(HttpStatus.methodNotAllowed, 'Method not allowed');
  }
  final cardCode = int.tryParse(decodeRouteParam(code).trim());
  if (cardCode == null || cardCode <= 0) {
    return jsonError(HttpStatus.badRequest, '卡片编号非法: $code');
  }
  final repo = context.read<MycardPackRepository>();
  try {
    await repo.ensureLoaded();
  } on MycardPackDataException catch (e) {
    return jsonError(HttpStatus.serviceUnavailable, e.message);
  }

  final entries = await repo.packsOfCard(cardCode);
  return Response.json(
    body: {
      'cardCode': cardCode,
      'total': entries.length,
      'packs': [for (final entry in entries) entry.toJson()],
    },
  );
}
