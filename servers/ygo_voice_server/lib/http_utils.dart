/// 统一错误响应工具。
library;

import 'package:dart_frog/dart_frog.dart';

/// JSON 错误响应。
Response jsonError(int status, String message) => Response.json(
  statusCode: status,
  body: {'success': false, 'error': message},
);
