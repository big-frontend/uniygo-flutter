import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';

/// 应用启动时调用一次。域名、路径和短码由 InviteApi 统一校验。
void initInviteLinks(void Function(String) onLink) {
  if (kIsWeb) {
    // 在路由初始化前读取，避免开屏重定向覆盖邀请参数。
    onLink(Uri.base.toString());
    return;
  }
  if (defaultTargetPlatform != TargetPlatform.android &&
      defaultTargetPlatform != TargetPlatform.iOS) {
    return;
  }
  // app_links 会向第一个订阅者投递冷启动链接，无需再次取 initialLink。
  AppLinks().stringLinkStream.listen(
    onLink,
    onError: (Object error) => debugPrint('无法接收房间链接：${error.runtimeType}'),
  );
}
