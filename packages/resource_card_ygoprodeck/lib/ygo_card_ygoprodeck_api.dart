/// 纯 Dart 查询入口：只导出 API 客户端与字段映射，不注册服务、不依赖 Flutter。
///
/// 供 `resource_pack_ygoprodeck` 等资源包复用卡片解析。
library;

export 'src/ocg_strings.dart';
export 'src/ygoprodeck_api_client.dart' show YgoprodeckApiClient;
