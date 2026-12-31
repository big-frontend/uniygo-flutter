import 'dart:convert';

import 'package:biz/util/duel_invite.dart';
import 'package:http/http.dart' as http;

/// 仅向部署时指定的服务提交房间凭证。禁止按邀请链接提供的域名发请求。
class InviteApi {
  static const origin = String.fromEnvironment('INVITE_ORIGIN');
  static final instance = InviteApi(origin);
  final Uri? base;
  final http.Client? client;

  InviteApi(String origin, {this.client}) : base = _origin(origin);

  static Uri? _origin(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/')) {
      return null;
    }
    return uri;
  }

  static final _id = RegExp(r'^[a-zA-Z0-9_-]{22}$');

  String? idOf(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (base == null ||
        uri == null ||
        uri.scheme != 'https' ||
        uri.userInfo.isNotEmpty ||
        uri.host.isEmpty ||
        uri.origin != base!.origin) {
      return null;
    }
    final parts = uri.pathSegments;
    final id = parts.length == 2 && parts.first == 'i'
        ? parts.last
        : (uri.path == '/' ? uri.queryParameters['invite'] : null);
    return id != null && _id.hasMatch(id) ? id : null;
  }

  Future<Map<String, dynamic>> _send(http.Request request) async {
    request.followRedirects = false;
    final client = this.client ?? http.Client();
    try {
      final response = await client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 8));
      if (response.statusCode == 410 || response.statusCode == 404) {
        throw const InviteError('邀请已过期或不存在，请房主重新分享');
      }
      if (response.statusCode ~/ 100 != 2) throw const FormatException();
      return jsonDecode(utf8.decode(response.bodyBytes))
          as Map<String, dynamic>;
    } on InviteError {
      rethrow;
    } catch (_) {
      throw const InviteError('邀请服务暂不可用，请稍后重试');
    } finally {
      if (this.client == null) client.close();
    }
  }

  Future<String> publish(String local) async {
    if (base == null) throw const InviteError('未配置邀请服务');
    final invite = DuelInvite.tryParse(local);
    if (invite == null ||
        !invite.hasServerHint ||
        invite.roomId.length > DuelInvite.maxRoomIdLength) {
      throw const InviteError('该房间无法生成邀请链接');
    }
    final request = http.Request('POST', base!.resolve('/api/invites'))
      ..headers['content-type'] = 'application/json; charset=utf-8'
      ..body = jsonEncode({
        'room': invite.roomId,
        'h': invite.host,
        'p': invite.port,
      });
    final id = (await _send(request))['id'];
    if (id is! String || !_id.hasMatch(id)) throw const InviteError('邀请链接无效');
    return base!.resolve('/i/$id').toString();
  }

  Future<String> resolve(String id) async {
    if (base == null || !_id.hasMatch(id)) throw const InviteError('邀请链接无效');
    final data = await _send(
      http.Request('GET', base!.resolve('/api/invites/$id')),
    );
    final room = data['room'], host = data['h'], port = data['p'];
    if (room is! String ||
        room.trim().isEmpty ||
        room.length > DuelInvite.maxRoomIdLength ||
        host is! String ||
        host.trim().isEmpty ||
        port is! int ||
        port < 1 ||
        port > 65535) {
      throw const InviteError('房间邀请数据无效');
    }
    return DuelInvite.buildLink(room, host: host, port: port);
  }
}

class InviteError implements Exception {
  const InviteError(this.message);
  final String message;
  @override
  String toString() => message;
}
