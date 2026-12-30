/// 统一错误/成功响应工具。
library;

import 'package:dart_frog/dart_frog.dart';

/// JSON 错误响应。
Response jsonError(int status, String message) => Response.json(
  statusCode: status,
  body: {'success': false, 'error': message},
);

/// 统一成功响应。
Response jsonSuccess([Map<String, dynamic>? extra]) => Response.json(
  body: {'success': true, ...?extra},
);

/// 解码路由参数：dart_frog 不做 URL 解码，真实请求里卡组名、卡包 id 等是
/// 百分号编码的；解码失败（已是明文）时原样返回。
String decodeRouteParam(String value) {
  try {
    return Uri.decodeComponent(value);
  } catch (_) {
    return value;
  }
}
