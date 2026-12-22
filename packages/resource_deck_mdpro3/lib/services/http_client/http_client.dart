/// 平台条件导出：native 用标准 IOClient（保持 TLS 校验），
/// Web 用标准 Client（浏览器管理证书）。
library;

export 'platform.web.dart' if (dart.library.io) 'platform.native.dart';
