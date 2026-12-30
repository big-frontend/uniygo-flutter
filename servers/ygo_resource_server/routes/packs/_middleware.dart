import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:resource_pack_mycard/ygo_pack_mycard.dart';

/// 按数据目录缓存仓库实例：卡包数据只在进程内首次请求时解析一次。
final _repositories = <String, MycardPackRepository>{};

/// 注入卡包仓库。数据目录优先取环境变量 `PACK_DATA_DIR`，否则按仓库布局
/// 依次探测 resource_pack_mycard 子模块里的 vendor/ygopro-card-list。
Handler middleware(Handler handler) {
  final dir = _resolvePackDataDir();
  final repo = _repositories.putIfAbsent(dir, () => MycardPackRepository(dir));
  return handler.use(provider<MycardPackRepository>((_) => repo));
}

String _resolvePackDataDir() {
  final override = Platform.environment['PACK_DATA_DIR'];
  if (override != null && override.isNotEmpty) return override;
  const candidates = [
    // 在 servers/ygo_resource_server 下运行（dart_frog dev / dart test）。
    '../../packages/resource_pack_mycard/vendor/ygopro-card-list',
    // 在仓库根目录运行。
    'packages/resource_pack_mycard/vendor/ygopro-card-list',
    // 数据随服务一起分发时（如容器里拷到 /app/vendor）。
    'vendor/ygopro-card-list',
  ];
  for (final candidate in candidates) {
    if (Directory(candidate).existsSync()) return candidate;
  }
  return candidates.first;
}
