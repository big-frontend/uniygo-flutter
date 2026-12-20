/// 平台条件导出：native 用标准 IOClient（保持 TLS 校验），
/// Web 用标准 Client（浏览器管理证书）。
library;

export 'http_client_factory_stub.dart'
    if (dart.library.io) 'http_client_factory_io.dart';
