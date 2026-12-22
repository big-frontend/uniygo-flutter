import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

/// 原生端按接口 URL 直连；代理与 HTTPS 证书校验由标准 HttpClient 管理。
http.Client createDeckHttpClient() {
  final io = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  return IOClient(io);
}
